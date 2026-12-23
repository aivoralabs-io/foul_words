# frozen_string_literal: true

module FoulWords
  # A text as code points, each with its place in the original.
  class Source
    attr_reader :original, :points

    def initialize(text)
      @original = text.codepoints
      @points = @original
    end

    def start(index) = index
    def stop(index) = index + 1
  end

  # The visible text of a fragment of HTML. A block tag parts the words around it, an inline one does not. An entity is
  # one character. Attributes, comments, scripts and styles are left out.
  class HtmlSource < Source
    INLINE = %w[a abbr acronym b bdi bdo big cite code data del dfn em font i ins kbd label mark q s samp small span
                strike strong sub sup time tt u var wbr].to_h { [_1, true] }.freeze
    HIDDEN = %w[script style].to_h { [_1, true] }.freeze
    ENTITIES = { 'amp' => 38, 'lt' => 60, 'gt' => 62, 'quot' => 34, 'apos' => 39, 'nbsp' => 160, 'shy' => 173,
                 'zwj' => 0x200D, 'zwnj' => 0x200C, 'ast' => 42, 'commat' => 64, 'dollar' => 36, 'excl' => 33,
                 'period' => 46, 'comma' => 44, 'lowbar' => 95, 'hyphen' => 0x2010, 'ZeroWidthSpace' => 0x200B }.freeze
    LONGEST_NAME = 16
    LESS, MORE, SLASH, BANG, AMPERSAND, SEMICOLON, DASH, EQUALS = '<>/!&;-='.codepoints
    QUOTES = [34, 39].freeze

    def initialize(text)
      super
      @points = []
      @starts = []
      @stops = []
      @unclosed = false # once a tag has no end the rest is text: the end is never looked for twice
      read
    end

    def start(index) = @starts[index]
    def stop(index) = @stops[index]

    private

    def read
      pos = 0
      while (point = @original[pos])
        stop = case point
               when LESS then skip_markup(pos)
               when AMPERSAND then read_entity(pos)
               end
        pos = stop || add(point, pos, pos + 1)
      end
    end

    def add(point, start, stop)
      @points << point
      @starts << start
      @stops << stop
      stop
    end

    def skip_markup(pos)
      return if @unclosed
      return skip_comment(pos) if @original[pos + 1] == BANG

      closing = @original[pos + 1] == SLASH
      name = tag_name(closing ? pos + 2 : pos + 1)
      return if name.empty?

      stop = tag_end(pos + 1) or return
      add(Characters::BREAK_POINT, pos, pos) unless INLINE[name]
      HIDDEN[name] && !closing ? skip_hidden(stop, name) : stop
    end

    def tag_name(pos)
      name = @original[pos, LONGEST_NAME].to_a.pack('U*')[/\A[a-z][a-z0-9]*/i]
      name.to_s.downcase
    end

    def tag_end(pos)
      quote = nil
      while (point = @original[pos])
        pos += 1
        if quote
          quote = nil if point == quote
        elsif point == MORE
          return pos
        elsif QUOTES.include?(point) && @original[pos - 2] == EQUALS
          quote = point
        end
      end
      @unclosed = true
      nil
    end

    def skip_comment(pos)
      return tag_end(pos) unless @original[pos + 2] == DASH && @original[pos + 3] == DASH

      pos += 4
      while (point = @original[pos])
        pos += 1
        return pos if point == MORE && @original[pos - 2] == DASH && @original[pos - 3] == DASH
      end
      @unclosed = true
      nil
    end

    # To the closing tag, or to the end of the text as a browser does.
    def skip_hidden(pos, name)
      pos += 1 while @original[pos] && !(@original[pos] == LESS && @original[pos + 1] == SLASH && tag_name(pos + 2) == name)
      pos
    end

    def read_entity(pos)
      length = (2..LONGEST_NAME).find { @original[pos + _1] == SEMICOLON } or return
      point = decode(@original[(pos + 1)...(pos + length)].pack('U*')) or return
      add(point, pos, pos + length + 1)
    end

    def decode(name)
      point = case name
              when /\A#x\h{1,6}\z/i then name[2..].hex
              when /\A#\d{1,7}\z/ then name[1..].to_i
              else ENTITIES[name]
              end
      point if point&.between?(1, 0x10FFFF) && !point.between?(0xD800, 0xDFFF)
    end
  end
end
