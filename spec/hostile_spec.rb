# frozen_string_literal: true

RSpec.describe 'Long and hostile texts' do
  let(:filter) { FoulWords::Filter.new.tap { _1.foul?('x') } }

  def seconds
    Array.new(2) do
      start = Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID)
      yield
      Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID) - start
    end.min
  end

  size = 100_000
  texts = {
    'one letter' => 'х' * size,
    'one Latin letter' => 'f' * size,
    'letters apart' => 'х ' * (size / 2),
    'a word apart, over and over' => 'х у й ' * (size / 6),
    'foul words only' => 'хуй ' * (size / 4),
    'a foul word without an end' => "хуй#{'х' * size}",
    'prefixes without a stem' => 'недозапере' * (size / 10),
    'signs' => 'a$' * (size / 2),
    'masks' => 'х*' * (size / 2),
    'only masks' => '*' * size,
    'digits' => '4' * size,
    'ordinary sentences' => 'Команда. Class: ok. ' * (size / 20),
    'digits and letters' => 'x4' * (size / 2),
    'dots' => 'х.у.' * (size / 4),
    'short joints' => 'ab.c.' * (size / 5),
    'combining marks' => "х#{0x0301.chr('UTF-8') * size}",
    'invisible characters' => "хуй#{0x200B.chr('UTF-8') * size}",
    'at signs' => 'a@' * (size / 2),
    'addresses' => 'a.a@a.aa ' * (size / 9),
    'parts of an address' => "#{'a.' * (size / 2)}a@site.example",
    'links' => 'http://' * (size / 7),
    'open tags' => '<a' * (size / 2),
    'open tags with quotes' => '<a b="' * (size / 6),
    'comments' => '<!--' * (size / 4),
    'scripts' => '<script>' * (size / 8),
    'ampersands' => '&' * size,
    'transliteration' => 'shchshch' * (size / 8)
  }

  texts.each do |name, text|
    [false, true].each do |html|
      it "reads #{name} in linear time#{' as HTML' if html}" do
        whole = seconds { filter.censor(text, html:) }
        quarter = seconds { filter.censor(text[0, text.length / 4], html:) }

        expect(whole).to be < (quarter * 10) + 0.3
      end
    end
  end
end
