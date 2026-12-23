# frozen_string_literal: true

require_relative 'lib/foul_words/version'

Gem::Specification.new do |spec|
  spec.name = 'foul_words'
  spec.version = FoulWords::VERSION
  spec.authors = ['Aivora Labs']
  spec.summary = 'Finds and censors foul language in Ukrainian, Russian, English and 22 more languages.'
  spec.description = 'A filter of foul language for comments, reviews, profiles and chats. Dictionaries of stems with ' \
                     'prefixes, endings and exceptions, tricks read without false alarms on ordinary words, exact places ' \
                     'in the original text, HTML kept intact. Pure Ruby, no dependencies, linear time.'
  spec.homepage = 'https://github.com/aivoralabs-io/foul_words'
  spec.licenses = ['MIT', 'CC-BY-4.0']
  spec.required_ruby_version = '>= 3.2'
  spec.metadata = {
    'source_code_uri' => spec.homepage,
    'changelog_uri' => "#{spec.homepage}/blob/main/CHANGELOG.md",
    'bug_tracker_uri' => "#{spec.homepage}/issues",
    'rubygems_mfa_required' => 'true'
  }
  spec.files = Dir['lib/**/*.{rb,yml}'] + %w[CHANGELOG.md LICENSE NOTICE README.md]
end
