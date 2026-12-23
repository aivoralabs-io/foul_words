# frozen_string_literal: true

module FoulWords
  # Some letters to read as one word: a range of two parallel arrays, the letters as written and without accents.
  Span = Struct.new(:raws, :bases, :from, :to, :kinds, :repeated, :accented) do
    def size = to - from
    def scripts = kinds & Characters::SCRIPTS
    def digits? = kinds.anybits?(Characters::DIGIT)

    # The letters as they are: no digits among them and no repeated ones.
    def exact? = !repeated && !digits?
  end

  # A word of a text and what parts it from the word before.
  Word = Struct.new(:span, :gap, :gap_size)

  # Letters, signs and masks without a space or another separator between them; +words+ are the indexes of its words.
  Run = Struct.new(:span, :words)

  # The words of a source, in one pass over it. Links and addresses of mail are left out.
  class Tokens
    include Characters

    SPACED = 1
    LINE = 2
    JOINT = 4   # a character that people put between the letters of one word
    MARKED = 8  # any other one
    BROKEN = 16

    JOINTS = '.-_~*|·•‐‑'.codepoints.to_h { [_1, true] }.freeze
    COLON, SLASH, DOT, AT, LESS, MORE, QUOTE = ':/.@<>"'.codepoints
    SCHEMES = %w[http https ftp mailto tg viber].map(&:codepoints).freeze
    WWW = 'www'.codepoints.freeze
    LONGEST_DOMAIN = 253

    attr_reader :words, :runs, :raws, :places

    def initialize(source)
      @points = source.points
      @raws = []
      @bases = []
      @places = [] # where each letter is in the source
      @words = []
      @runs = []
      @memo = {}
      @gap = BROKEN
      @gap_size = 0
      start_run
      read
    end

    # Whether the letter was written as a capital.
    def capital?(index) = @points[@places[index]] != @raws[index]

    private

    def read
      pos = 0
      while (point = @points[pos])
        kind, raw, base = Characters.fetch(point, @memo)
        pos = if kind <= WORD
                add_letter(kind, raw, base, pos)
              else
                add_other(kind, point, pos)
              end
      end
      close_run
    end

    def add_letter(kind, raw, base, pos)
      if @from
        @repeated ||= raw == @raws[-1]
        @kinds |= kind
      else
        @from = @raws.size
        @kinds = kind
        @repeated = @accented = false
      end
      @accented ||= raw != base
      push(raw, base, pos)
    end

    def add_other(kind, point, pos)
      case kind
      when IGNORED then return pos + 1
      when ACCENT then return add_accent(point, pos)
      when APOSTROPHE then return pos + 1 if inside_word?(pos)
      when SIGN, MASK
        return skip_address(pos) if point == AT && address?(pos)

        return add_sign(point, pos)
      end
      return skip_link(pos) if link?(point, pos)

      close_run
      widen_gap(gap_of(kind, point))
      pos + 1
    end

    def push(raw, base, pos)
      @raws << raw
      @bases << base
      @places << pos
      pos + 1
    end

    def add_accent(mark, pos)
      if @from
        key = (@raws[-1] << Lexicon::SHIFT) | mark
        composed = @memo.fetch(-key) { @memo[-key] = Characters.compose(@raws[-1], mark) }
        if composed
          _, @raws[-1], @bases[-1] = Characters.fetch(composed, @memo)
          @accented ||= @raws[-1] != @bases[-1]
        end
      end
      pos + 1
    end

    def add_sign(point, pos)
      close_word
      @signs = true
      widen_gap(JOINTS[point] ? JOINT : MARKED)
      push(point, point, pos)
    end

    # The apostrophe of Cyrillic words is a part of them; the one of the others parts them (he'll is not hell).
    def inside_word?(pos)
      @from && @kinds == CYRILLIC && @points[pos + 1] && Characters.fetch(@points[pos + 1], @memo).first == CYRILLIC
    end

    def gap_of(kind, point)
      case kind
      when SPACE then SPACED
      when NEWLINE then LINE
      when BREAK then BROKEN
      else JOINTS[point] ? JOINT : MARKED
      end
    end

    def widen_gap(gap)
      @gap |= gap
      @gap_size += 1
    end

    def close_word
      return unless @from

      @words << Word.new(span(@from, @kinds, @repeated, @accented), @gap, @gap_size)
      @run_kinds |= @kinds
      @run_repeated ||= @repeated
      @run_accented ||= @accented
      @from = nil
      @gap = @gap_size = 0
    end

    def close_run
      close_word
      if @signs && @run_kinds.anybits?(SCRIPTS)
        @runs << Run.new(span(@run_from, @run_kinds, @run_repeated, @run_accented), @run_word...@words.size)
      end
      start_run
    end

    def start_run
      @signs = @run_repeated = @run_accented = false
      @run_kinds = 0
      @run_from = @raws.size
      @run_word = @words.size
    end

    def span(from, kinds, repeated, accented) = Span.new(@raws, @bases, from, @raws.size, kinds, repeated, accented)

    # "https:" before two slashes, "www" before a dot.
    def link?(point, pos)
      return false unless @from && [COLON, DOT].include?(point)

      return written?(WWW) if point == DOT

      scheme = SCHEMES.find { written?(_1) }
      scheme && (scheme.size > 5 || @points[pos + 1] == SLASH)
    end

    # Whether the open word is this one. A slice of the letters would do, but it makes Ruby copy all of them at the next push.
    def written?(word)
      @raws.size - @from == word.size && word.each_with_index.all? { |letter, index| @raws[@from + index] == letter }
    end

    def skip_link(pos)
      forget(@from)
      pos += 1 while @points[pos] && !link_end?(@points[pos])
      pos
    end

    def link_end?(point)
      [BREAK_POINT, LESS, MORE, QUOTE].include?(point) || Characters.fetch(point, @memo).first.anybits?(SPACE | NEWLINE)
    end

    # name@host.domain
    def address?(pos)
      return false unless @from && @kinds & SCRIPTS == LATIN && @places[-1] == pos - 1

      stop = host_end(pos + 1)
      host = @points[(pos + 1)...stop].pack('U*')
      host.match?(/\A[a-z0-9-]+(?:\.[a-z0-9-]+)*\.[a-z]{2,}\.?\z/i)
    end

    def host_end(pos)
      stop = pos
      stop += 1 while stop - pos < LONGEST_DOMAIN && @points[stop]&.<(128) && @points[stop].chr.match?(/[a-z0-9.-]/i)
      stop
    end

    def skip_address(pos)
      stop = host_end(pos + 1)
      from = @from
      # the parts of the name before a dot, a dash or an underscore are words already
      while (word = @words.last) && word.span.to == from && @gap == JOINT && @gap_size == 1
        from = word.span.from
        @gap = word.gap
        @gap_size = word.gap_size
        @words.pop
      end
      forget(from)
      stop
    end

    # Drops what was read since +from+ and starts anew after it.
    def forget(from)
      [@raws, @bases, @places].each { |list| list.slice!(from..) }
      @from = nil
      close_run if from > @run_from
      start_run
      @gap = BROKEN
      @gap_size = 0
    end
  end
end
