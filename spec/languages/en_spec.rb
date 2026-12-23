# frozen_string_literal: true

RSpec.describe 'English' do
  let(:filter) { FoulWords::Filter.new }

  it 'finds the words with their prefixes and endings' do
    expect(missed(<<~WORDS)).to eq []
      fuck / fucks / fucked / fucking / fucker / fuckers / fuckface / motherfucker / motherfucking / clusterfuck / fuk / fck
      cunt / cunts / cocksucker / cocksucking / nigger / niggers / nigga / mofo / fcuk / phuck
      bitch / bitches / bitching / bitchy / asshole / assholes / dumbass / jackass / arsehole / dickhead / dickheads
      bastard / bastards / whore / whores / slut / sluts / slutty / faggot / faggots / fag / twat / wanker / retard / retarded
      douchebag / scumbag / shithead / shitface / skank / spic / kike / raghead / bellend / tosser
      shit / shits / shitty / bullshit / horseshit / shitting / shitload / cock / dick / dicks / pussy / pussies / ass / arse
      tits / titties / boobs / cumshot / damn / goddamn / crap / crappy / piss / pissed / wank / jizz / blowjob / dildo / bollocks
    WORDS
  end

  it 'finds the words in sentences' do
    expect(found("What the fuck is this bullshit? You're a dick's dick.")).to eq %w[fuck bullshit dick dick]
  end

  it 'leaves ordinary words alone' do
    expect(wrongly_found(<<~WORDS)).to eq []
      class / classic / glass / grass / bass / brass / mass / pass / passed / passion / compass / embassy / assassin / assassinate
      assess / assessment / asset / assign / assist / associate / association / assume / assure / harass / cassette / as / As's
      cockpit / cocktail / cockroach / cockerel / peacock / hancock / shuttlecock / weathercock / cockney / cocky / cook / coke
      dictionary / dickens / predict / dickey / medick / document / cucumber / circumstance / accumulate / cumulative / scum
      shiitake / shitake / Shiite / mishit / shift / shirt / sheet / short / shot / shut / hello / he'll / she'll / shell
      analysis / analyst / canal / banal / annals / annal / penistone / pen is mine / therapist / grape / drape
      titan / title / titanic / titanium / constitution / substitute / competition / stitch / kitchen / pitch / ditch / witch
      niggle / niggardly / snigger / niger / nigeria / nigh / knight / night / fagot / bassoon / fugue / fukushima / Fukuoka
      pussycat / pussyfoot / push / pus / puss in boots / wankel engine / swank / wink / who're / whole / where / chore / ashore
      slutsk / slot / slat / bastion / custard / mustard / retardant / flame retarded cable / spice / spick / spicy / hospice
      arsenal / arsenic / parse / coarse / sparse / hoarse / arson / scrap / scrape / crape / pissarro / mission / kiss
      booby trap / book / boot / boom / bobby / clitic / hoe / shoe / hotel / hooter / country / county / count / cant
      curvy / muddily / joppa / Uranus / bangkok / luck / duck / buck / tuck / stuck / Buckfast / firetruck / puck / fact / folk
    WORDS
  end

  it 'leaves names alone' do
    expect(wrongly_found(<<~WORDS)).to eq []
      Scunthorpe / Penistone / Lightwater / Clitheroe / Cockermouth / Cockburn / Essex / Sussex / Middlesex / Arsenal
      Shitterton / Dickinson / Dick Cheney / Dick Van Dyke / Philip K. Dick / Moby Dick / Moby-Dick / Tom, Dick and Harry
      Hitchcock / Hancock / Babcock / Alcock / Cassandra / Assad / Assisi / Matsushita / Fuchs / Focke / Wang / Hui
      Huy / Quang Huy / Phuket / Pussy Riot / Bitcheno / Bassett / Massachusetts / Titicaca / Nigel / Pakistan / Skanska
      eBay / Eberhard / Ebenezer / Ebola / Ebbe / Mandy / Blyth / Suki / Loch Ness / Pizarro / Sukarno / Mudar / Huelva / huevos
    WORDS
  end

  it 'leaves whole sentences alone' do
    expect(wrongly_found(<<~TEXT)).to eq []
      The assassin passed the class in Scunthorpe and had a cocktail with Mr Hancock.
      I'll assume she'll assess it; we'll see if he'll analyse the mass of the glass.
      A. S. Smith, F. U. Carter and C. U. North wrote it.
      Use a*b, x*y*z and 2**3; print %s and #tag; mail to shop@site.example.
      My phone is an A55, yours is an iPhone 5s; the code is B17 and the size 10x15.
      Blue tits, coal tits and a cock-a-doodle-doo at the spotted dick stall.
    TEXT
  end
end
