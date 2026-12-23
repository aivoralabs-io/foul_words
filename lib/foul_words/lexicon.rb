# frozen_string_literal: true

module FoulWords
  # A compiled set of entries "prefixes + stem + endings": one automaton whose transitions are a single Hash of integers.
  # The time of a search grows with the length of the word, not with the number of the entries.
  class Lexicon
    # +ending+ is the root of the endings allowed, nil when anything may follow the stem.
    Entry = Struct.new(:stem, :degree, :prefixes, :ending)

    # How the characters of a word are read: +options+ maps a character to pairs [characters after it, letters read];
    # a character without options is read as itself when the reader is +open+, and fits nothing otherwise.
    Reader = Struct.new(:options, :open)

    NO_PREFIX = 1
    SHIFT = 21
    CONTEXTS = 1 << 20

    attr_reader :size, :entries

    # +rows+: arrays [prefixes, prefix required, stem, endings or nil, degree]; the letters are arrays of code points.
    def initialize(rows)
      @next = {}
      @size = 0
      @prefix_ends = {}
      @stem_ends = {}
      @finals = {}
      @entries = []
      build(rows)
      @stem_ends.each_value(&:freeze)
      [@next, @prefix_ends, @stem_ends, @finals, @entries, self].each(&:freeze)
    end

    def transitions = @next.size

    # The strongest entry the whole word seq[from...to] is, read letter by letter.
    def plain(seq, from, to)
      best = after_prefix(seq, from, to, NO_PREFIX, nil)
      node = @prefix_root
      while from < to && (node = @next[(node << SHIFT) | seq[from]])
        from += 1
        prefixes = @prefix_ends[node]
        best = after_prefix(seq, from, to, prefixes, best) if prefixes
      end
      best
    end

    # The strongest entry among all the readings of the word; repeated letters may count as one.
    # +letters+ are what a masked letter may be, nil when masks are not to be read.
    def loose(seq, from, to, reader, letters = nil)
      best = nil
      seen = {}
      stack = [from, @stem_root, NO_PREFIX, from, @prefix_root, 0]
      until stack.empty?
        context = stack.pop
        node = stack.pop
        pos = stack.pop
        key = ((((pos - from) * @size) + node) * CONTEXTS) + context
        next if seen[key]

        seen[key] = true
        best = branch(stack, pos, node, context, best)
        if pos == to
          best = stronger(best, @entries[context]) if @finals[node]
        elsif Characters::MASK_SET[seq[pos]]
          unmask(stack, pos, node, context, letters)
        else
          advance(stack, seq, pos, to, node, context, reader)
        end
      end
      best
    end

    # Whether some entry may begin with these two characters.
    def starts?(first, second, reader)
      [@stem_root, @prefix_root].any? do |root|
        readings(first, reader).any? do |tail, letters|
          next tail.first == second if tail.any?

          node = follow(root, letters)
          node && (first == second || continues?(node, second, reader) ||
            (@prefix_ends[node] && continues?(@stem_root, second, reader)))
        end
      end
    end

    # The longest entry that begins at +from+, wherever it ends, and its end: for the scripts written without spaces.
    def longest(seq, from, to)
      node = @stem_root
      found = nil
      while from < to && (node = @next[(node << SHIFT) | seq[from]])
        from += 1
        found = [@entries[@stem_ends[node].first], from] if @stem_ends[node]
      end
      found
    end

    private

    def build(rows)
      @prefix_root = add_node
      groups = {}
      rows.map(&:first).uniq.reject(&:empty?).each_with_index { |prefixes, index| groups[prefixes] = 2 << index }
      groups.each { |prefixes, bit| prefixes.each { |prefix| mark(insert(@prefix_root, prefix), bit) } }

      @stem_root = add_node
      nodes = rows.map { |_, _, stem,| insert(@stem_root, stem) }
      @endings_from = @size
      rows.zip(nodes).each_with_object({}) { |(row, node), roots| add_entry(row, node, groups, roots) }
    end

    def add_entry((prefixes, required, stem, endings, degree), node, groups, roots)
      allowed = (groups[prefixes] || 0) | (required ? 0 : NO_PREFIX)
      ending = endings && (roots[endings] ||= insert_endings(endings))
      (@stem_ends[node] ||= []) << @entries.size
      @entries << Entry.new(stem.pack('U*').freeze, degree, allowed, ending).freeze
    end

    def insert_endings(endings)
      root = add_node
      endings.each { @finals[insert(root, _1)] = true }
      root
    end

    def insert(node, points)
      points.each { |point| node = (@next[(node << SHIFT) | point] ||= add_node) }
      node
    end

    def mark(node, bit) = @prefix_ends[node] = (@prefix_ends[node] || 0) | bit

    def add_node = (@size += 1) - 1

    def after_prefix(seq, pos, to, prefixes, best)
      node = @stem_root
      while node
        @stem_ends[node]&.each do |index|
          entry = @entries[index]
          next if entry.prefixes.nobits?(prefixes)

          best = stronger(best, entry) if entry.ending.nil? || ends?(seq, pos, to, entry.ending)
        end
        break if pos == to

        node = @next[(node << SHIFT) | seq[pos]]
        pos += 1
      end
      best
    end

    def ends?(seq, pos, to, node)
      while pos < to
        return false unless (node = @next[(node << SHIFT) | seq[pos]])

        pos += 1
      end
      @finals[node]
    end

    # The states reached without reading a character: a stem after a prefix, an ending after a stem.
    def branch(stack, pos, node, context, best)
      prefixes = @prefix_ends[node]
      stack.push(pos, @stem_root, prefixes) if prefixes
      @stem_ends[node]&.each do |index|
        entry = @entries[index]
        next if entry.prefixes.nobits?(context)

        entry.ending ? stack.push(pos, entry.ending, index) : best = stronger(best, entry)
      end
      best
    end

    # A masked letter is looked for in the stem only: in an ending too many words would fit.
    def unmask(stack, pos, node, context, letters)
      return if letters.nil? || node < @stem_root || node >= @endings_from

      letters.each do |letter|
        target = @next[(node << SHIFT) | letter]
        stack.push(pos + 1, target, context) if target
      end
    end

    def advance(stack, seq, pos, to, node, context, reader)
      readings(seq[pos], reader).each do |tail, letters|
        stop = pos + 1 + tail.size
        next if stop > to || (tail.any? && seq[pos + 1, tail.size] != tail)
        next unless (target = follow(node, letters))

        stack.push(stop, target, context)
        run = stop
        run += 1 while run < to && seq[run] == seq[stop - 1]
        stack.push(run, target, context) if run > stop
      end
    end

    def readings(point, reader) = reader.options[point] || (reader.open ? [[[], [point]]] : [])

    def continues?(node, point, reader)
      readings(point, reader).any? { |tail, letters| tail.any? || follow(node, letters) }
    end

    def follow(node, letters)
      letters.each { |letter| return nil unless (node = @next[(node << SHIFT) | letter]) }
      node
    end

    def stronger(best, entry)
      return entry if best.nil? || entry.degree > best.degree

      entry.degree == best.degree && entry.stem.length > best.stem.length ? entry : best
    end
  end
end
