# frozen_string_literal: true

module FoulWords
  # The languages turned on, read together, and what only the filter knows: the words the caller added and allowed.
  class Dictionary
    CUSTOM = 'custom'

    attr_reader :languages

    def initialize(codes, words, allow)
      @languages = (codes.map { FoulWords.language(_1) } + custom(words, allow)).freeze
      @phrases = index(&:foul)
      @allowed_phrases = index(&:allowed)
      freeze
    end

    # Pairs [phrase, language] whose first word begins as the span.
    def phrases(span) = @phrases[key(span.bases, span.from, span.to)]&.select { |_, at| at.zero? }

    # Triples [phrase, place of the word in it, language] with a word that begins as the span.
    def allowed_phrases(span) = @allowed_phrases[key(span.bases, span.from, span.to)] || []

    def phrases? = @phrases.any?

    def particle?(point) = @languages.any? { _1.particle?(point) }

    private

    def key(points, from, to) = (points[from] << Lexicon::SHIFT) | (to - from > 1 ? points[from + 1] : 0)

    def index
      @languages.each_with_object({}) do |language, phrases|
        yield(language).phrases.each do |phrase|
          phrase.words.each_with_index do |word, at|
            word = word.map { Characters.describe(_1).last }
            (phrases[key(word, 0, word.size)] ||= []) << [phrase, at, language].freeze
          end
        end
      end.freeze
    end

    # The words of the caller make a language for each script they are written in.
    def custom(words, allow)
      words = { strong: words } unless words.is_a?(Hash)
      lines = words.flat_map { |degree, list| Array(list).map { [degree.to_s, _1.to_s] } } + Array(allow).map { [nil, _1.to_s] }
      lines.group_by { |_, line| script(line) }.map do |script, group|
        listed = group.group_by(&:first).transform_values { |pairs| pairs.map(&:last) }
        Language.new({ 'language' => CUSTOM, 'script' => script, 'allow' => listed.delete(nil), 'words' => listed })
      end
    end

    def script(line)
      letter = line[/\p{L}/] or raise ArgumentError, "no letters in #{line.inspect}"
      Language::SCRIPTS.key(Characters.describe(letter.ord).first)
    end
  end
end
