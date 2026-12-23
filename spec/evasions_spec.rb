# frozen_string_literal: true

RSpec.describe 'Tricks' do
  let(:filter) { FoulWords::Filter.new }
  let(:strange) { 0x200B.chr('UTF-8') }

  it 'reads letters of another script that look the same' do
    expect(missed(<<~WORDS)).to eq []
      xуй / хyй / xyй / нaхуй / пиздeц / cука / сyка / бляTь / мудaк / пiдор / fuсk / ѕhit  / жoпa
      cyka / xyu / xyuня
    WORDS
  end

  it 'reads transliteration' do
    expect(missed(<<~WORDS)).to eq []
      nahuy / nahui / pohuy / khuy / huylo / huilo / huynya / huinya / nihuya / dohuya / pizda / pizdec / pizdets / pizdetc
      blyat / blyad / bliat / blya / suka / suchka / kurva / mudak / pidor / pidoras / pidar / zalupa / dolboeb / dovboyob
      zaebal / zaebali / zayibav / yobaniy / jopa / zhopa / govno / hivno / shlyuha / shlyukha / ohuel
    WORDS
  end

  it 'reads digits and signs as letters' do
    expect(missed(<<~WORDS)).to eq []
      sh1t / 5hit / b1tch / a$$hole / @ss / a$$ / fuck3r / d1ck / cun7 / $hit / sh!t / b!tch / wh0re / pu$$y / n1gger
      6лядь / 6ля / бл9дь / пи3да / пи3дец / cyk@ / сук@ / муд@к / ж0па / г0вно / хуй123 / 88fuck88 / nu3da / 4мо
    WORDS
  end

  it 'reads masked letters' do
    expect(missed(<<~WORDS)).to eq []
      х*й / п*зда / п**да / п*здець / бл*дь / бл*ть / с*ка / *с*ка* / м*дак / ж*па / х#й / х**ня / пи**ець / з*їбав
      f*ck / f**k / f*cking / f***ing / sh*t / b*tch / c*nt / a**hole / d*ck / f#ck / motherf*cker
    WORDS
  end

  it 'joins the letters written apart' do
    expect(missed(<<~WORDS)).to eq []
      х у й / х.у.й / х . у . й / х-у-й / х_у_й / х*у*й / х/у/й / с у к а / С У К А / и д и   н а х у й / пішов ти на х у й
      f u c k / f.u.c.k / f-u-c-k / f u c k y o u / you s h i t / b.i.t.c.h / c у к а / я с у к а / хх уу йй / f'u'c'k
      х.уй / ху.й / пи.з.да / с-ука / f.uck / f_uck / ш-люха / Х.УЙ
    WORDS
    expect(filter.foul?("х\nу\nй")).to be true
  end

  it 'reads repeated letters as one' do
    expect(missed(<<~WORDS)).to eq []
      хууууй / ххххуууййй / сууука / сукааааа / бляяяяя / блядььь / пиздееец / жооопа / fuuuuck / fuuck / shiiiit / biiitch
      asssshole / asssss / ниггггер / ссссать
    WORDS
  end

  it 'reads decorated letters, accents and invisible characters' do
    expect(missed(<<~WORDS)).to eq []
      ｆｕｃｋ / 𝐟𝐮𝐜𝐤 / 𝓯𝓾𝓬𝓴 / ⓕⓤⓒⓚ / 🅵🆄🅲🅺 / 🅕🅤🅒🅚 / ꜰᴜᴄᴋ / fück / fúck / ху́й / сýка / ЁБАНЫЙ / ёбаный
    WORDS
    expect(found("f#{strange}u#{strange}c#{strange}k")).to eq ["f#{strange}u#{strange}c#{strange}k"]
    expect(filter.foul?("х#{0xAD.chr('UTF-8')}уй")).to be true
    expect(filter.foul?('хуй'.unicode_normalize(:nfd))).to be true
    zalgo = 'сука'.each_char.map { |letter| letter + [0x0335, 0x0321, 0x0489].pack('U*') }.join
    expect(filter.foul?(zalgo)).to be true
  end

  it 'does not make foul words of ordinary ones' do
    expect(wrongly_found(<<~WORDS)).to eq []
      а у й / я у х / к о м а н д а / с т р а х у й / S c u n t h o r p e / c l a s s / a b c d e f / і о у е
      A55 / 455 / 5s / 1st / B2B / 4x4 / 3D / 100к / 10шт / x*y / a*b*c / 5*5 / **жирний** / *курсив* / C# / F#
      т.е. / т.д. / и.о. / к.т.н. / e-mail / e.g. / U.S.A. / р.р. / P.S. / а/с / г.Удачный / м.Удачне / 1-й / 2-х / 5-ти
      http://site.example/fuck / https://www.site.example/suka?x=хуй / www.cunt.example / ass@site.example / big.dick@site.example
      їжа! / а!!! / |а|б|в| / @assistant / #class / $100 / 50% / 100$ / :) / <3 / ... / ___ / a_b_c / o_O / x_x
      хааай / ооо / аааа / мммм / нееее / so cooool / bookkeeper / Аннали / аналл / вввечері / гуддд
    WORDS
  end
end
