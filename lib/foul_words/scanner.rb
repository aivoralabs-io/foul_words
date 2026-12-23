# frozen_string_literal: true

module FoulWords
  # What was found: the places of the first and of the last letter in the source.
  Hit = Struct.new(:from, :to, :degree, :stem, :language)

  # Looks for the entries of a dictionary in the words of a text. Each trick has its own step, and a step reads only what
  # looks like the trick, so ordinary words are compared as they are written.
  class Scanner
    include Characters

    LONGEST = 40       # letters of a word with signs in it or with separators between its letters
    WIDEST_GAP = 5     # characters between the letters of a word written apart
    SHORTEST_CHAIN = 3
    KATAKANA = 0x30A1..0x30FC

    def initialize(dictionary, source, degree)
      @dictionary = dictionary
      @languages = dictionary.languages
      @degree = degree
      @tokens = Tokens.new(source)
      @words = @tokens.words
      @found = {} # the indexes of the words that were found
    end

    def each_hit(&)
      each_word(&)
      each_phrase(&) if @dictionary.phrases?
      each_run(&)
      each_chain(&)
      each_joined(&)
    end

    private

    # --- words as they are

    def each_word(&)
      @words.each_with_index do |word, index|
        span = word.span
        next if span.scripts.zero?

        each_piece(span, index, &) if span.scripts.anybits?(LETTER)
        next if span.size < 2

        hit = read_word(span)
        report(hit, index..index, &) if hit && !allowed_phrase?(index)
      end
    end

    def read_word(span)
      return read(span) unless span.digits?

      read(span) || (read(core(span)) if digit?(span, span.from) || digit?(span, span.to - 1))
    end

    # The word without the digits around it.
    def core(span)
      from = span.from
      to = span.to
      from += 1 while digit?(span, from)
      to -= 1 while digit?(span, to - 1)
      range(span, from, to)
    end

    # The words inside a text without spaces.
    def each_piece(span, index, &)
      @languages.each do |language|
        next if language.segmented? || span.scripts.nobits?(language.script)

        pos = span.from
        while pos < span.to
          entry, stop = language.foul.own.longest(span.raws, pos, span.to)
          _, allowed = language.allowed.own.longest(span.raws, pos, span.to)
          if entry && allowed.to_i < stop && whole?(span, pos, stop)
            report(Hit.new(pos, stop - 1, entry.degree, entry.stem, language.code), index..index, &)
          end
          pos = [stop, allowed, pos + 1].compact.max
        end
      end
    end

    # A borrowed word is not cut out of a longer one: katakana is written in a row to the end of the word.
    def whole?(span, from, to)
      [[from - 1, from], [to - 1, to]].none? do |pair|
        pair.all? { |pos| pos.between?(span.from, span.to - 1) && KATAKANA.cover?(span.raws[pos]) }
      end
    end

    # --- phrases

    def each_phrase(&)
      @words.each_with_index do |word, index|
        @dictionary.phrases(word.span)&.each do |phrase, _, language|
          next unless phrase_at?(phrase, index, language)

          words = index..(index + phrase.words.size - 1)
          report(Hit.new(word.span.from, @words[words.last].span.to - 1, phrase.degree, phrase.text, language.code),
                 words, &)
        end
      end
    end

    def allowed_phrase?(index)
      @dictionary.allowed_phrases(@words[index].span).any? do |phrase, at, language|
        index >= at && phrase_at?(phrase, index - at, language)
      end
    end

    def phrase_at?(phrase, index, language)
      phrase.words.each_with_index.all? do |letters, at|
        word = @words[index + at] or next false
        next false if at.positive? && (word.gap.anybits?(Tokens::BROKEN) || word.gap_size > WIDEST_GAP)

        same?(letters, word.span, language)
      end
    end

    def same?(letters, span, language)
      open = letters.last == Language::ANY.ord
      size = letters.size - (open ? 1 : 0)
      return false unless open ? span.size >= size : span.size == size

      size.times.all? { language.fold(span.raws[span.from + _1], span.bases[span.from + _1]) == letters[_1] }
    end

    # --- signs and asterisks among the letters

    def each_run(&)
      @tokens.runs.each do |run|
        next if run.span.size > LONGEST * 2 || found?(run.words)

        spans = [trim(run.span, MASK | SIGN), trim(run.span, MASK)].compact.uniq { [_1.from, _1.to] }
        hit = spans.each do |span|
          found = read(span) if span.size.between?(3, LONGEST) && readable?(span)
          break found if found
        end
        report(hit, run.words, &) if hit.is_a?(Hit)
      end
    end

    # Without the masks (and the signs) around the letters; nil when none is left among them.
    def trim(span, kinds)
      from = span.from
      to = span.to
      from += 1 while from < to && sign?(span.raws[from], kinds)
      to -= 1 while to > from && sign?(span.raws[to - 1], kinds)
      range(span, from, to) if (from...to).any? { sign?(span.raws[_1], MASK | SIGN) }
    end

    def sign?(point, kinds) = Characters.fetch(point, {}).first.anybits?(kinds)

    # At least half of a masked word is to be seen.
    def readable?(span)
      masks = (span.from...span.to).count { MASK_SET[span.raws[_1]] }
      masks <= span.size - masks
    end

    # --- letters written apart: "w o r d", "w.o.r.d"

    def each_chain(&)
      each_group(->(word) { single?(word.span) },
                 ->(word) { word.gap.nobits?(Tokens::BROKEN) && word.gap_size <= WIDEST_GAP }) do |words|
        read_chain(words, &) if words.size >= SHORTEST_CHAIN
      end
    end

    # One letter, maybe repeated.
    def single?(span)
      return true if span.size == 1

      span.repeated && ((span.from + 1)...span.to).all? { span.raws[_1] == span.raws[span.from] }
    end

    # The whole chain is one word, or a wider gap parts its words, or a word of one letter stands before it ("a", "i").
    def read_chain(words, &)
      return if read_apart(words, &)
      return if read_parts(words, &)
      return unless @dictionary.particle?(letter(words.first))

      # one letter only: without two of them an ordinary word may turn into a foul one
      read_apart((words.first + 1)..words.last, &)
    end

    def read_parts(words, &)
      narrow = words.drop(1).map { @words[_1].gap_size }.min
      parts = words.slice_when { |_, index| @words[index].gap_size > narrow }.to_a
      return false if parts.one?

      parts.select { _1.size >= SHORTEST_CHAIN }.map { read_apart(_1.first.._1.last, &) }.any?
    end

    def letter(index) = @words[index].span.raws[@words[index].span.from]

    # --- a separator inside a word: "w.ord"

    def each_joined(&)
      each_group(->(_) { true }, ->(word) { word.gap == Tokens::JOINT && word.gap_size <= 2 }) do |words|
        next if words.size < 2 || words.none? { single?(@words[_1].span) } || words.all? { single?(@words[_1].span) }

        read_apart(words, &) unless new_word?(words)
      end
    end

    # A capital after the separator begins another word ("st.Name"), unless all of it is in capitals.
    def new_word?(words)
      return false if words.drop(1).none? { @tokens.capital?(@words[_1].span.from) }

      !words.all? { |index| (@words[index].span.from...@words[index].span.to).all? { @tokens.capital?(_1) } }
    end

    # Groups of words next to each other that fit, each group with the indexes of its words.
    def each_group(fits, follows)
      from = nil
      @words.each_with_index do |word, index|
        fit = fits.call(word)
        next if from && fit && follows.call(word)

        yield from..(index - 1) if from
        from = fit ? index : nil
      end
      yield from..(@words.size - 1) if from
    end

    def read_apart(words, &)
      spans = words.map { @words[_1].span }
      size = spans.sum(&:size)
      return false if size > LONGEST || size < SHORTEST_CHAIN || found?(words)

      hit = read(join(spans)) or return false
      hit.from = spans.first.from
      hit.to = spans.last.to - 1
      report(hit, words, &)
      true
    end

    def join(spans)
      raws = spans.flat_map { _1.raws[_1.from..._1.to] }
      bases = spans.flat_map { _1.bases[_1.from..._1.to] }
      range(Span.new(raws, bases), 0, raws.size)
    end

    # --- reading

    # A span over other letters of the same arrays.
    def range(span, from, to)
      kinds = 0
      repeated = accented = false
      (from...to).each do |pos|
        kinds |= Characters.fetch(span.raws[pos], {}).first
        repeated ||= pos > from && span.raws[pos] == span.raws[pos - 1]
        accented ||= span.raws[pos] != span.bases[pos]
      end
      Span.new(span.raws, span.bases, from, to, kinds, repeated, accented)
    end

    def digit?(span, pos) = span.raws[pos].between?(48, 57)

    # The strongest entry of all the languages that the letters are, unless some language allows the word.
    def read(span)
      return if span.scripts.zero? || (span.digits? && !lettered?(span))

      language, entry = best(span)
      return if entry.nil? || entry.degree < @degree || allowed?(span)

      Hit.new(span.from, span.to - 1, entry.degree, entry.stem, language.code)
    end

    # A code or a size is not a word: digits are read as letters when there are no more of them than of letters.
    def lettered?(span)
      digits = (span.from...span.to).count { digit?(span, _1) }
      digits * 2 <= span.size && span.size - digits > 1
    end

    def best(span)
      found = nil
      @languages.each do |language|
        entry = find(language, language.foul, span)
        found = [language, entry] if entry && (found.nil? || entry.degree > found.last.degree)
      end
      found
    end

    def allowed?(span) = @languages.any? { find(_1, _1.allowed, span) }

    def find(language, entries, span)
      seq, from, to = letters(language, span)
      exact = span.exact? && span.kinds <= WORD
      if span.scripts == language.script
        exact ? entries.own.plain(seq, from, to) : entries.own.loose(seq, from, to, language.native, language.letters)
      elsif span.scripts.anybits?(language.script)
        entries.own.loose(seq, from, to, language.mixed, language.letters)
      elsif span.scripts == LATIN || entries.other
        find_foreign(language, entries, seq, from, to, exact)
      end
    end

    # A word in another script than that of the language.
    def find_foreign(language, entries, seq, from, to, exact)
      other = entries.other
      written = exact ? other.plain(seq, from, to) : other.loose(seq, from, to, language.native) if other
      return written if written || entries.transliterated.nil? || to - from < 2
      return unless language.transliterated?(seq[from], seq[from + 1])

      entries.transliterated.loose(seq, from, to, language.look_alikes) ||
        entries.transliterated.loose(seq, from, to, language.transliteration)
    end

    def letters(language, span)
      return [span.raws, span.from, span.to] unless span.accented

      seq = (span.from...span.to).map { language.fold(span.raws[_1], span.bases[_1]) }
      [seq, 0, seq.size]
    end

    def found?(words) = words.any? { @found[_1] }

    def report(hit, words)
      return if hit.degree < @degree

      words.each { @found[_1] = true }
      yield Hit.new(@tokens.places[hit.from], @tokens.places[hit.to], hit.degree, hit.stem, hit.language)
    end
  end
end
