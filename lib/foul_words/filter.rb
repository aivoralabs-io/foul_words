# frozen_string_literal: true

module FoulWords
  # A foul word in a text. +text[start...finish]+ is the word, with the tags inside it when the text is HTML;
  # +word+ is what a reader sees. +stem+ is the entry of the dictionary, +language+ its language, :custom for the words
  # of the caller, +degree+ is :mild, :insult or :strong.
  Match = Data.define(:word, :start, :finish, :language, :degree, :stem) do
    def range = start...finish
    def length = finish - start
  end

  # A filter with its own languages and words. It may be shared by threads: nothing in it changes after it is made, and
  # the dictionaries are read once, at the first text.
  class Filter
    STAR = '*'

    attr_reader :languages

    # languages:: codes of FoulWords.languages, all of them are looked for in every text
    # degree::    the lowest degree to find
    # words::     words to add: an array (they are :strong) or a hash { degree => array }; "word*" is any word that
    #             begins so, several words are a phrase
    # allow::     words never to find, in the same form
    # html::      whether the texts are HTML
    def initialize(languages: DEFAULT_LANGUAGES, degree: :mild, words: [], allow: [], html: false)
      @languages = Array(languages).map(&:to_sym).uniq.freeze
      @languages.each { |code| raise UnknownLanguage, "unknown language: #{code}" unless FoulWords.known?(code) }
      @degree = rank(degree)
      words.each_key { rank(_1) } if words.is_a?(Hash)
      @words = words.dup.freeze
      @allow = allow.dup.freeze
      @html = html
      @lock = Mutex.new
    end

    def foul?(text, degree: nil, html: @html)
      scan(source(text, html), degree) { return true }
      false
    end

    # The foul words in the order they stand in the text, never overlapping.
    def matches(text, degree: nil, html: @html)
      source = source(text, html)
      hits(source, degree).map do |hit|
        word = source.points[hit.from..hit.to]
        word.delete(Characters::BREAK_POINT)
        Match.new(word: word.pack('U*'), start: source.start(hit.from), finish: source.stop(hit.to),
                  language: hit.language, degree: DEGREES.key(hit.degree), stem: hit.stem)
      end
    end

    # The text with the foul words hidden. One character in +with+ takes the place of each character of the word, spaces
    # stay; a longer string, an empty one or what a proc returns for the match is put instead of the word.
    def censor(text, with: STAR, degree: nil, html: @html)
      source = source(text, html)
      found = hits(source, degree)
      return text.to_s if found.empty?

      matches = with.respond_to?(:call) ? matches(text, degree:, html:) : []
      output = source.original.dup
      found.each_with_index do |hit, index|
        value = with.respond_to?(:call) ? with.call(matches[index]).to_s : with
        value.length == 1 ? fill(output, source, hit, value.ord) : replace(output, source, hit, value)
      end
      output.flatten.compact.pack('U*')
    end

    private

    def rank(degree)
      DEGREES.fetch(degree.to_sym) { raise ArgumentError, "unknown degree: #{degree}, one of #{DEGREES.keys.join(', ')}" }
    end

    def source(text, html)
      text = text.to_s
      text = text.encode(Encoding::UTF_8, invalid: :replace, undef: :replace) unless text.encoding == Encoding::UTF_8
      text = text.scrub unless text.valid_encoding?
      html ? HtmlSource.new(text) : Source.new(text)
    end

    def dictionary = @dictionary || @lock.synchronize { @dictionary ||= Dictionary.new(@languages, @words, @allow) }

    def scan(source, degree, &) = Scanner.new(dictionary, source, degree ? rank(degree) : @degree).each_hit(&)

    def hits(source, degree)
      all = []
      scan(source, degree) { all << _1 }
      last = -1
      all.sort_by { [_1.from, -_1.to, -_1.degree] }.select { |hit| hit.from > last && (last = hit.to) }
    end

    def fill(output, source, hit, point)
      each_character(source, hit) do |index, visible|
        next if visible.zero? || [visible].pack('U').match?(/[[:space:]]/)

        clear(output, source, index)
        output[source.start(index)] = point
      end
    end

    def replace(output, source, hit, value)
      each_character(source, hit) { |index,| clear(output, source, index) }
      output[source.start(hit.from)] = value.encode(Encoding::UTF_8).codepoints
    end

    def each_character(source, hit)
      (hit.from..hit.to).each { yield _1, source.points[_1] }
    end

    def clear(output, source, index) = (source.start(index)...source.stop(index)).each { output[_1] = nil }
  end
end
