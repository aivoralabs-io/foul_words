# frozen_string_literal: true

module FoulWords
  # What each character is for the scanner: its kind, its lower case form and its base letter without accents.
  # Decorated letters (full width, circled, mathematical, squared, small capitals) are read as plain ones.
  module Characters
    LATIN = 1
    CYRILLIC = 2
    GREEK = 4
    LETTER = 8 # of any other script
    DIGIT = 16
    SCRIPTS = LATIN | CYRILLIC | GREEK | LETTER
    WORD = SCRIPTS | DIGIT

    SIGN = 32       # may stand for a letter: @ $ ! | + and the euro sign
    MASK = 64       # hides one letter
    IGNORED = 128   # invisible: zero width characters, soft hyphens, direction marks
    ACCENT = 256    # a combining mark
    SPACE = 512
    NEWLINE = 1024
    APOSTROPHE = 2048
    OTHER = 4096
    BREAK = 8192    # what stands before and after it is never one word

    BREAK_POINT = 0 # the code point the HTML source puts between blocks

    SIGNS = '@$!|+€'.codepoints.freeze
    MASKS = '*#%•●∗✱█■'.codepoints.freeze
    MASK_SET = MASKS.to_h { [_1, true] }.freeze
    APOSTROPHES = "'’ʼ`‘′".codepoints.freeze
    NEWLINES = [10, 13, 0x2028, 0x2029].freeze
    # fillers of Hangul, the grapheme joiner and the variation selectors: letters or marks nobody sees
    INVISIBLE = [0x034F, 0x115F, 0x1160, 0x3164, 0xFFA0, *0xFE00..0xFE0F].to_h { [_1, true] }.freeze
    BLANK_BRAILLE = 0x2800

    # letters that Unicode does not decompose
    BASES = { 'ґ' => 'г', 'ø' => 'o', 'ł' => 'l', 'đ' => 'd', 'ı' => 'i', 'ħ' => 'h', 'ŧ' => 't', 'ƒ' => 'f' }.freeze
    # letters of their own, though Unicode decomposes them
    WHOLE = %w[й ї].freeze
    SMALL_CAPITALS = 'ᴀʙᴄᴅᴇꜰɢʜɪᴊᴋʟᴍɴᴏᴘʀꜱᴛᴜᴠᴡʏᴢ'.chars.zip('abcdefghijklmnoprstuvwyz'.chars).to_h.freeze
    SQUARED = [0x1F150, 0x1F170].freeze # the capital A of the filled circles and of the filled squares

    MARK_RANGES = [0x0300..0x036F, 0x0483..0x0489, 0x1AB0..0x1AFF, 0x1DC0..0x1DFF, 0x20D0..0x20FF,
                   0xFE20..0xFE2F].freeze
    TABLE_SIZE = 0x530

    class << self
      # [kind, lower case code point, base code point]
      def describe(point)
        return [BREAK, point, point].freeze if point == BREAK_POINT

        char = [point].pack('U')
        kind = plain_kind(point, char)
        kind ? [kind, point, point].freeze : letter(point, char)
      end

      # The description, remembered in +memo+ for the characters outside the table.
      def fetch(point, memo) = TABLE[point] || (memo[point] ||= describe(point))

      # The letter that a base and a combining mark make, when Unicode has one.
      def compose(point, mark)
        composed = [point, mark].pack('U2').unicode_normalize(:nfc)
        composed.length == 1 ? composed.ord : nil
      end

      def mark?(point) = MARK_RANGES.any? { _1.cover?(point) }

      private

      def plain_kind(point, char)
        return SIGN if SIGNS.include?(point)
        return MASK if MASK_SET[point]
        return APOSTROPHE if APOSTROPHES.include?(point)
        return NEWLINE if NEWLINES.include?(point)
        return IGNORED if INVISIBLE[point] || char.match?(/\p{Cf}/)
        return ACCENT if mark?(point)

        SPACE if char.match?(/[[:space:]]/) || point == BLANK_BRAILLE
      end

      def letter(point, char)
        plain = decorated(point, char) || char.unicode_normalize(:nfkc).downcase
        plain = plain.unicode_normalize(:nfd)[0] if plain.length > 1
        [letter_kind(plain), plain.ord, base(plain).ord].freeze
      end

      def decorated(point, char)
        start = SQUARED.find { (_1..(_1 + 25)).cover?(point) }
        start ? ('a'.ord + point - start).chr : SMALL_CAPITALS[char]
      end

      def base(plain)
        return plain if WHOLE.include?(plain)
        return BASES[plain] if BASES.key?(plain)

        first, *rest = plain.unicode_normalize(:nfd).chars
        rest.all? { mark?(_1.ord) } ? first : plain
      end

      def letter_kind(plain)
        case plain
        when /\p{Latin}/ then LATIN
        when /\p{Cyrillic}/ then CYRILLIC
        when /\p{Greek}/ then GREEK
        when /\p{Nd}/ then DIGIT
        when /\p{L}|\p{M}/ then LETTER
        else OTHER
        end
      end
    end

    TABLE = Array.new(TABLE_SIZE) { describe(_1) }.freeze
  end
end
