# frozen_string_literal: true

# Processor time and memory of the filter: ruby -Ilib benchmark/run.rb
require 'foul_words'
require 'objspace'

def milliseconds
  start = Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID)
  yield
  (Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID) - start) * 1000
end

def median(times, &) = Array.new(times) { milliseconds(&) }.sort[times / 2]

def memory
  3.times { GC.start }
  ObjectSpace.memsize_of_all
end

UKRAINIAN = 'Замовляли тут уже втретє, і цього разу команда магазину приємно здивувала: посилку привезли наступного дня, ' \
            'усе ціле, а менеджерка передзвонила й уточнила розмір сукні. Єдине, що засмутило, — коробка трохи пом’ята. '
RUSSIAN = 'Заказывали здесь уже в третий раз, и команда магазина приятно удивила: посылку привезли на следующий день, всё ' \
          'целое, а менеджер перезвонил и уточнил размер. Себе взяли бы ещё одну такую же, но учёба началась. '
ENGLISH = 'This is the third time we ordered here and the class of the service has not changed: the parcel came the next ' \
          'day, everything was in one piece, and the manager called back to assess the size of the dress. '
FOUL = 'Та яка ж це хуйня, с у к а, sh1t! '

def text(size, *parts) = (parts.join * ((size / parts.join.length) + 1))[0, size]

puts "Ruby #{RUBY_VERSION} #{RUBY_PLATFORM}\n\n"

puts 'Dictionaries              entries  transitions   load, ms   memory, KB'
FoulWords.languages.sort_by { [FoulWords::DEFAULT_LANGUAGES.index(_1) || 9, _1] }.each do |code|
  before = memory
  time = milliseconds { FoulWords.language(code) }
  size = FoulWords.language(code).size
  puts format('%-24<code>s %8<entries>d %12<transitions>d %10.1<time>f %12<memory>d',
              code:, time:, memory: (memory - before) / 1024, **size)
end

texts = {
  'a comment of 500, Ukrainian' => text(500, UKRAINIAN),
  'a comment of 500, Russian' => text(500, RUSSIAN),
  'a comment of 500, English' => text(500, ENGLISH),
  'a comment of 500, foul' => text(500, UKRAINIAN, FOUL),
  '100 000 characters, mixed' => text(100_000, UKRAINIAN, RUSSIAN, ENGLISH),
  '100 000 characters, foul' => text(100_000, UKRAINIAN, FOUL, RUSSIAN, FOUL, ENGLISH, FOUL),
  '1 000 000 characters, mixed' => text(1_000_000, UKRAINIAN, RUSSIAN, ENGLISH)
}
filter = FoulWords::Filter.new
filter.foul?('warm up')

puts "\nTime, ms (uk, ru, en)            foul?   censor   censor, HTML"
texts.each do |name, value|
  times = [1000 / Math.sqrt(value.length), 3].max.to_i
  html = "<p>#{value}</p>"
  puts format('%-30<name>s %8.2<foul>f %8.2<censor>f %14.2<html>f',
              name:, foul: median(times) { filter.foul?(value) }, censor: median(times) { filter.censor(value) },
              html: median(times) { filter.censor(html, html: true) })
end
