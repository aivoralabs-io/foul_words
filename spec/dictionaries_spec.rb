# frozen_string_literal: true

require 'open3'
require 'rbconfig'
require 'tmpdir'

RSpec.describe 'Dictionaries' do
  own = %i[uk ru en]
  imported = FoulWords.languages - own

  it 'has the languages of the README' do
    expect(imported).to eq %i[cs da de el es es_419 fi fr hu id it ja ko nl no pl pt pt_br ro sv th tr]
  end

  imported.each do |code|
    it "finds every entry of #{code}" do
      filter = FoulWords::Filter.new(languages: code)
      entries = YAML.safe_load_file(File.join(FoulWords::DATA, 'languages', "#{code}.yml")).dig('words', 'insult')

      expect(entries.reject { filter.foul?(_1) }).to eq []
    end
  end

  it 'reads a file only when its language is needed' do
    script = <<~RUBY
      require 'foul_words'
      loaded = -> { FoulWords.instance_variable_get(:@languages).keys }
      filter = FoulWords::Filter.new(languages: :en)
      before = loaded.call
      filter.foul?('x')
      print [before, loaded.call].inspect
    RUBY
    output, = Open3.capture2(RbConfig.ruby, '-Ilib', '-e', script)

    expect(output).to eq '[[], [:en]]'
  end

  it 'reads an accent of its own as another letter' do
    filter = FoulWords::Filter.new(languages: %i[es de])

    expect(filter.foul?('coño')).to be true
    expect(filter.foul?('cono')).to be false
    expect(filter.foul?('Scheiße')).to be true
  end

  it 'finds the words of a script without spaces inside a text' do
    filter = FoulWords::Filter.new(languages: :ja)

    expect(filter.matches('この下衆野郎はどこだ').map { [_1.word, _1.start] }).to eq [['下衆野郎', 2]]
    expect(filter.foul?('バケツとファックスとスケッチ')).to be false
  end

  describe 'a language from outside' do
    let(:file) do
      <<~YAML
        language: eo
        name: Esperanto
        script: latin
        alphabet: ĉĝĥĵŝŭ
        particles: a
        prefixes:
          dir: el en for
        endings:
          noun: o oj on ojn
        look_alikes:
          k: "%"
        stems:
          strong:
            - dir | merd | noun
          mild:
            - "+ dir | pis | noun"
        words:
          insult: [aĉulo, stulta kapo]
        allow:
          - formerdo
      YAML
    end
    let(:filter) { FoulWords::Filter.new(languages: :eo) }

    around do |example|
      Dir.mktmpdir do |dir|
        path = File.join(dir, 'eo.yml')
        File.write(path, file)
        FoulWords.register(path)
        example.run
      end
    end

    it 'is searched as the ones of the gem' do
      expect(filter.matches('Merdo! Elmerdoj, enpiso, aĉulo kaj stulta kapo').map { [_1.word, _1.degree] })
        .to eq [['Merdo', :strong], ['Elmerdoj', :strong], ['enpiso', :mild], ['aĉulo', :insult], ['stulta kapo', :insult]]
      expect(filter.matches('piso formerdo merdisto aculo')).to eq []
      expect(filter.foul?('stulta %apo')).to be false
      expect(FoulWords.languages).to include(:eo)
    end
  end

  it 'refuses a file that is not there' do
    expect { FoulWords.register('/nowhere/xx.yml') }.to raise_error(FoulWords::Error, /no such file/)
  end
end
