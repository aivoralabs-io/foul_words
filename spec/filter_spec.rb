# frozen_string_literal: true

RSpec.describe FoulWords::Filter do
  subject(:filter) { described_class.new }

  describe '#matches' do
    it 'says what was found and where' do
      text = 'Ну і хуйня, shit!'
      first, second = filter.matches(text)

      expect(first).to have_attributes(word: 'хуйня', start: 5, finish: 10, length: 5, range: 5...10, language: :uk,
                                       degree: :strong, stem: 'хуй')
      expect(second).to have_attributes(word: 'shit', language: :en, degree: :mild)
      expect(text[second.range]).to eq 'shit'
    end

    it 'gives the places in the original text, whatever the trick' do
      text = "Ой, с у к а! Та х#{0x200B.chr('UTF-8')}у#{0x0301.chr('UTF-8')}й, ｆｕｃｋ і f*ck 👍🏽 сууука"

      expect(filter.matches(text).map { text[_1.range] })
        .to eq ['с у к а', "х#{0x200B.chr('UTF-8')}у#{0x0301.chr('UTF-8')}й", 'ｆｕｃｋ', 'f*ck', 'сууука']
    end

    it 'finds all the languages in one text, next to each other' do
      expect(filter.matches('хуй,сука;fuck/shit blyat').map(&:word)).to eq %w[хуй сука fuck shit blyat]
    end

    it 'never gives overlapping matches' do
      matches = filter.matches('fuck*shit х у й хуй-сука f.u.c.k.shit')

      expect(matches.each_cons(2)).to all(satisfy { |one, other| one.finish <= other.start })
    end

    it 'finds nothing in an empty text, in nil and in punctuation' do
      expect([nil, '', ' ', "\n", '!!!', '* * *', '@'].flat_map { filter.matches(_1) }).to eq []
    end

    it 'reads other encodings and survives broken ones' do
      expect(filter.foul?('хуй'.encode('Windows-1251'))).to be true
      expect(filter.foul?("\xFF\xFE fuck \xD1")).to be true
      expect(filter.foul?('fuck'.b)).to be true
    end
  end

  describe 'degrees' do
    it 'finds the degree asked and the stronger ones' do
      text = 'shit, bitch, fuck'

      expect(filter.matches(text).map(&:degree)).to eq %i[mild insult strong]
      expect(filter.matches(text, degree: :insult).map(&:word)).to eq %w[bitch fuck]
      expect(described_class.new(degree: :strong).matches(text).map(&:word)).to eq %w[fuck]
      expect(filter.foul?('shit', degree: :insult)).to be false
    end

    it 'refuses an unknown degree' do
      expect { filter.foul?('x', degree: :awful) }.to raise_error(ArgumentError, /unknown degree/)
      expect { described_class.new(degree: :awful) }.to raise_error(ArgumentError)
    end
  end

  describe '#censor' do
    it 'keeps the length and what is around the words' do
      text = 'Та хуйня, а не "fuck" (сука)!'

      expect(filter.censor(text)).to eq 'Та *****, а не "****" (****)!'
      expect(filter.censor(text).length).to eq text.length
    end

    it 'keeps the spaces of a word written apart' do
      expect(filter.censor('ой х у й!')).to eq 'ой * * *!'
    end

    it 'puts what the caller wants' do
      expect(filter.censor('oh shit', with: '#')).to eq 'oh ####'
      expect(filter.censor('oh shit!', with: '[censored]')).to eq 'oh [censored]!'
      expect(filter.censor('oh shit!', with: '')).to eq 'oh !'
      expect(filter.censor('oh shit!', with: ->(match) { match.word[0] + ('*' * (match.length - 1)) })).to eq 'oh s***!'
    end

    it 'does not touch a clean text' do
      expect(filter.censor('Привіт, команда!')).to eq 'Привіт, команда!'
      expect(filter.censor(nil)).to eq ''
    end

    it 'leaves nothing to find' do
      text = 'х.у.й, sh1t, сууука, f u c k, блядь'

      expect(filter.foul?(filter.censor(text))).to be false
    end
  end

  describe 'words of the caller' do
    it 'adds words, stems and phrases, with the same tricks read' do
      filter = described_class.new(words: ['спам*', 'купи дешево', 'foobar'])

      expect(filter.matches('СПАМери! Купи дешево f00bar').map { [_1.word, _1.language, _1.degree] })
        .to eq [['СПАМери', :custom, :strong], ['Купи дешево', :custom, :strong], ['f00bar', :custom, :strong]]
      expect(filter.foul?('купи дорого')).to be false
    end

    it 'takes the degree of the words' do
      filter = described_class.new(words: { mild: ['бовдур'], insult: ['зрадник*'] })

      expect(filter.matches('бовдур і зрадники').map(&:degree)).to eq %i[mild insult]
      expect(filter.matches('бовдур і зрадники', degree: :insult).map(&:word)).to eq ['зрадники']
    end

    it 'leaves the allowed ones alone' do
      filter = described_class.new(allow: ['хер', 'dick*', 'ass kicking'])

      expect(filter.matches('Хер, Dickhead, ass kicking')).to eq []
      expect(filter.matches('херня, ass').map(&:word)).to eq %w[херня ass]
    end

    it 'refuses a word without letters and an unknown degree' do
      expect { described_class.new(words: ['123']).foul?('x') }.to raise_error(ArgumentError, /no letters/)
      expect { described_class.new(words: { rude: ['x'] }) }.to raise_error(ArgumentError, /unknown degree/)
    end
  end

  describe 'languages' do
    it 'looks only for the languages asked' do
      filter = described_class.new(languages: :en)

      expect(filter.matches('fuck хуй blyat').map(&:word)).to eq %w[fuck]
    end

    it 'refuses an unknown one at once' do
      expect { described_class.new(languages: %i[en xx]) }.to raise_error(FoulWords::UnknownLanguage, /xx/)
    end
  end

  it 'is safe to share between threads' do
    filter = described_class.new
    results = Array.new(8) { Thread.new { Array.new(20) { filter.censor('хуй і sh1t, х*й') } } }.flat_map(&:value)

    expect(results.uniq).to eq ['*** і ****, ***']
  end

  describe 'links and addresses' do
    it 'leaves them alone and reads what is around' do
      text = 'сука https://site.example/fuck/хуй?q=shit fuck@site.example www.shit.example, хуй'

      expect(filter.censor(text)).to eq '**** https://site.example/fuck/хуй?q=shit fuck@site.example www.shit.example, ***'
    end
  end

  describe 'the default filter' do
    it 'stands behind the methods of the module' do
      expect(FoulWords.foul?('fuck')).to be true
      expect(FoulWords.censor('<b>fuck</b>', html: true, with: '-')).to eq '<b>----</b>'
      expect(FoulWords.matches('команда')).to eq []
    end
  end
end
