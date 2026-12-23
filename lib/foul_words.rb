# frozen_string_literal: true

require_relative 'foul_words/version'
require_relative 'foul_words/characters'
require_relative 'foul_words/lexicon'

# Finds foul language in a text and hides it. See FoulWords::Filter.
module FoulWords
  DATA = File.join(__dir__, 'foul_words', 'data').freeze
  DEGREES = { mild: 1, insult: 2, strong: 3 }.freeze
  DEFAULT_LANGUAGES = %i[uk ru en].freeze

  class Error < StandardError; end

  class UnknownLanguage < Error; end

  @lock = Mutex.new
  @paths = Dir[File.join(DATA, 'languages', '*.yml')].to_h { |path| [File.basename(path, '.yml').to_sym, path.freeze] }
  @languages = {}

  class << self
    def foul?(text, **) = default.foul?(text, **)
    def matches(text, **) = default.matches(text, **)
    def censor(text, **) = default.censor(text, **)

    # The filter behind the three methods above: the default languages, every degree.
    def default = @default || @lock.synchronize { @default ||= Filter.new }

    # The codes of all the languages known, loaded or not.
    def languages = @paths.keys.sort

    # Adds a dictionary file, or replaces the one of the same language.
    def register(path, language: File.basename(path, '.yml'))
      raise Error, "no such file: #{path}" unless File.file?(path)

      code = language.to_sym
      @lock.synchronize do
        @paths = @paths.merge(code => path.to_s.dup.freeze)
        @languages = @languages.except(code)
      end
      code
    end

    def known?(code) = @paths.key?(code)

    # The compiled dictionary; its file is read when it is asked for the first time.
    def language(code)
      @languages[code] || @lock.synchronize do
        @languages[code] || begin
          path = @paths.fetch(code) { raise UnknownLanguage, "unknown language: #{code}" }
          Language.load(path).tap { |language| @languages = @languages.merge(code => language) }
        end
      end
    end
  end
end

require_relative 'foul_words/language'
require_relative 'foul_words/source'
require_relative 'foul_words/tokens'
require_relative 'foul_words/dictionary'
require_relative 'foul_words/scanner'
require_relative 'foul_words/filter'
