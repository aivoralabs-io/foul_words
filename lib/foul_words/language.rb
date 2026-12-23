# frozen_string_literal: true

require 'yaml'

module FoulWords
  # The dictionary of one language, compiled from its file (the format: README, "Adding a language").
  class Language
    SCRIPTS = { 'latin' => Characters::LATIN, 'cyrillic' => Characters::CYRILLIC, 'greek' => Characters::GREEK,
                'other' => Characters::LETTER }.freeze
    ANY = '*'
    NOTHING = '0'
    REQUIRED = '+'

    # The entries to look for, or the ones to leave alone:
    # +own+ in the script of the language, +other+ in any other script as written, +transliterated+ read through
    # the look-alikes and the transliteration, +phrases+ of several words.
    Entries = Struct.new(:own, :other, :transliterated, :phrases)
    Phrase = Struct.new(:words, :degree, :text)

    class << self
      def load(path) = new(YAML.safe_load_file(path), code: File.basename(path, '.yml'))

      def alphabet(name)
        path = File.join(DATA, 'alphabets', "#{name}.yml")
        File.exist?(path) ? YAML.safe_load_file(path) : {}
      end
    end

    attr_reader :code, :script, :foul, :allowed, :native, :mixed, :look_alikes, :transliteration, :letters

    def initialize(data, code: nil)
      @code = (data['language'] || code).to_sym
      name = data['script'] || 'latin'
      @script = SCRIPTS.fetch(name)
      @segmented = data.fetch('segmented', true)
      data = self.class.alphabet(name).merge(data)
      @accents = data['alphabet'].to_s.codepoints.to_h { [_1, true] }.freeze
      @particles = data['particles'].to_s.delete(' ').codepoints.to_h { [_1, true] }.freeze
      build_readers(data['look_alikes'] || {}, data['transliteration'] || {})
      build_entries(data)
      freeze
    end

    # Whether the words are parted by spaces.
    def segmented? = @segmented

    # Whether the letter is a word by itself.
    def particle?(point) = @particles[point]

    # The letter as this language reads it: an accent stays only on the letters of its own alphabet.
    def fold(raw, base) = @accents[raw] ? raw : base

    # Whether a word in Latin letters may be one of the transliterated entries, by its first two characters.
    def transliterated?(first, second) = @starts[(first << Lexicon::SHIFT) | second]

    # The number of the entries and of the transitions of the automata.
    def size
      lexicons = [foul, allowed].flat_map { [_1.own, _1.other, _1.transliterated] }.compact
      { entries: lexicons.sum { _1.entries.size } + foul.phrases.size + allowed.phrases.size,
        transitions: lexicons.sum(&:transitions) }
    end

    private

    def build_readers(look_alikes, transliteration)
      looks = invert(look_alikes)
      sounds = sounds_of(transliteration)
      signs = looks.reject { |point, _| letter?(point) }
      foreign = looks.merge(sounds) { |_, one, other| (one + other).uniq }.reject { |point, _| native?(point) }

      @native = reader(signs, true)
      @mixed = reader(foreign, true)
      @look_alikes = reader(looks, false)
      @transliteration = reader(sounds.merge(signs), false)
    end

    def reader(options, open) = Lexicon::Reader.new(options.freeze, open).freeze

    def invert(look_alikes)
      look_alikes.each_with_object({}) do |(letter, signs), options|
        signs.to_s.each_codepoint { (options[_1] ||= []) << [[].freeze, points(letter).freeze].freeze }
      end
    end

    def sounds_of(transliteration)
      transliteration.each_with_object({}) do |(written, sounds), options|
        first, *tail = written.to_s.codepoints
        sounds.to_s.split.each { (options[first] ||= []) << [tail.freeze, points(_1).freeze].freeze }
      end
    end

    def kind(point) = Characters.describe(point).first
    def native?(point) = kind(point) == @script
    def letter?(point) = kind(point).anybits?(Characters::SCRIPTS)

    def build_entries(data)
      classes = { prefixes: data['prefixes'] || {}, endings: data['endings'] || {} }
      @foul = entries(lines(data, 'stems') + lines(data, 'words'), lines(data, 'transliterated'), classes)
      @allowed = entries(Array(data['allow']).map { [_1.to_s, 0] }, [], classes)
      @letters = @foul.own.entries.flat_map { _1.stem.codepoints }.uniq.freeze
      @starts = starts.freeze
    end

    def lines(data, section)
      (data[section] || {}).flat_map do |degree, lines|
        lines.map { [_1.to_s, DEGREES.fetch(degree.to_sym)] }
      end
    end

    def entries(lines, transliterated, classes)
      phrases, words = lines.partition { |line, _| phrase?(line) }
      own, other = words.partition { |line, _| native?((line.split('|')[1] || line)[/\p{L}/].ord) }
      Entries.new(Lexicon.new(rows(own, classes)),
                  (Lexicon.new(rows(other, classes)) if other.any?),
                  (Lexicon.new(rows(transliterated, classes)) if transliterated.any?),
                  phrases.map { |line, degree| phrase(line, degree) }.freeze).freeze
    end

    def phrase?(line) = !line.include?('|') && line.match?(/\p{L}[^\p{L}\p{M}\p{N}*]+\p{L}/)

    def phrase(line, degree)
      Phrase.new(line.scan(/[\p{L}\p{M}\p{N}]+\*?/).map { points(_1).freeze }.freeze, degree, line.freeze).freeze
    end

    # "prefixes | stem | endings", or a word, with an asterisk when anything may follow it.
    def rows(lines, classes)
      lines.map do |line, degree|
        prefixes, stem, endings = line.include?('|') ? line.split('|', 3).map(&:strip) : ['', *line.partition(ANY).first(2)]
        prefixes = prefixes.split
        endings = endings.split
        endings << NOTHING if endings.empty?
        required = !prefixes.delete(REQUIRED).nil?
        [expand(prefixes, classes[:prefixes]), required, points(stem),
         (expand(endings, classes[:endings]) unless endings.include?(ANY)), degree]
      end
    end

    def expand(names, classes)
      names.flat_map { |name| classes[name]&.split || [name] }.uniq
           .map { |part| part == NOTHING ? [] : points(part) }
    end

    # The letters of an entry in the form the texts are read in.
    def points(text)
      text.to_s.unicode_normalize(:nfc).codepoints.map do |point|
        _, raw, base = Characters.describe(point)
        fold(raw, base)
      end
    end

    # The pairs of the first two characters that the transliterated entries may begin with.
    def starts
      lexicon = @foul.transliterated or return {}
      [@look_alikes, @transliteration].each_with_object({}) do |reader, pairs|
        points = reader.options.keys
        points.product(points) do |first, second|
          pairs[(first << Lexicon::SHIFT) | second] = true if lexicon.starts?(first, second, reader)
        end
      end
    end
  end
end
