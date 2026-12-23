# frozen_string_literal: true

RSpec.describe 'HTML' do
  let(:filter) { FoulWords::Filter.new(html: true) }

  it 'keeps tags, attributes and links' do
    html = '<p class="fuck" data-x=\'shit\'>Ну <a href="https://site.example/хуй" title="хуй">хуй</a> &amp; <img src="ass.png" alt="cunt"></p>'

    expect(filter.censor(html)).to eq html.sub('>хуй<', '>***<')
  end

  it 'finds a word split by inline tags and keeps them' do
    expect(filter.censor('f<b>u</b>c<i class="x">k</i> <span>ху</span>й')).to eq '*<b>*</b>*<i class="x">*</i> <span>**</span>*'
    expect(filter.censor('х<b>у</b>й', with: '[x]')).to eq '[x]<b></b>'
  end

  it 'does not join the words of different blocks' do
    expect(filter.matches('<p>х</p><p>у</p><p>й</p><li>fu</li><li>ck</li>a<br>ss')).to eq []
  end

  it 'reads entities and never breaks them' do
    expect(filter.censor('&#1093;у&#x439; &quot;f&shy;uck&quot; &nbsp;&lt;shit&gt; &amp;')).to eq '*** &quot;*****&quot; &nbsp;&lt;****&gt; &amp;'
    expect(filter.matches('&copy; &unknown; &#0; &#xFFFFFFFF; & &;')).to eq []
  end

  it 'gives the places in the source' do
    html = '<p>х<b>у</b>й</p>'
    match = filter.matches(html).first

    expect(match.word).to eq 'хуй'
    expect(html[match.range]).to eq 'х<b>у</b>й'
  end

  it 'leaves comments, scripts and styles out' do
    html = '<!-- fuck > --><script>var fuck = "<p>";</script><style>.shit{}</style><!DOCTYPE html>ok'

    expect(filter.matches(html)).to eq []
    expect(filter.censor("#{html} fuck")).to eq "#{html} ****"
  end

  it 'reads what is not a tag as text' do
    expect(filter.matches('1 < 2 fuck > <3 shit').map(&:word)).to eq %w[fuck shit]
    expect(filter.matches('<b fuck').map(&:word)).to eq %w[fuck]
  end

  it 'reads tags as letters in a plain text' do
    expect(filter.matches('<p class="fuck">', html: false).map(&:word)).to eq %w[fuck]
  end
end
