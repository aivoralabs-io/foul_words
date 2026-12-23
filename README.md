# foul_words

Finds foul language in what people write — comments, reviews, profiles, chats — and hides it.

- **Ukrainian, Russian and English** with our own dictionaries: stems with the prefixes and endings they take, exceptions
  and a degree for each word. 22 more languages as plain lists, see [Languages](#languages).
- **Tricks are read**: `xyй`, `pizdec`, `sh1t`, `f**k`, `с у к а`, `х.у.й`, `fuuuck`, `ⓕⓤⓒⓚ`, zero-width characters.
- **Ordinary words are left alone**: страхувати, команда, себе, ссылка, Scunthorpe, assassin, cocktail, he'll.
- **Exact places** in the original text; HTML is kept intact, links are not touched.
- Pure Ruby, no dependencies, no Rails. Linear time whatever the text; no regular expression runs over the whole of it.

## Installation

```ruby
gem 'foul_words'
```

Ruby 3.2 or newer.

## Usage

```ruby
FoulWords.foul?('What a sh1tty day')            # => true
FoulWords.censor('What a shitty day')           # => "What a ****** day"
FoulWords.matches('oh, s h i t!').first
# => #<data FoulWords::Match word="s h i t", start=4, finish=11, language=:en, degree=:mild, stem="shit">
```

These use a filter of the default languages, `uk`, `ru` and `en`. Make your own to choose more; keep it, it may be shared
by threads:

```ruby
filter = FoulWords::Filter.new(
  languages: %i[uk en pl],          # all of them are looked for in every text, mixed ones too
  degree: :insult,                  # the lowest degree to find: :mild (default), :insult, :strong
  words: ['spam*', 'buy cheap'],    # words to add; or { mild: [...], insult: [...] }; :strong when it is a list
  allow: ['dick', 'crap*'],         # words never to find
  html: true                        # the texts are HTML
)

filter.foul?(text)
filter.matches(text, degree: :strong)
filter.censor(text, html: false)
```

`word*` is any word that begins so; several words are a phrase.

### Degrees

| Degree | What it is |
|---|---|
| `:strong` | obscene words and the worst slurs |
| `:insult` | words that abuse a person |
| `:mild` | rude and vulgar words |

Literary insults (*idiot*, *fool*), anatomy and names of peoples are not in our dictionaries.

### Matches

`text[match.start...match.finish]` (or `text[match.range]`) is the word in the original text, counted in characters. In
HTML it includes the tags inside the word, while `match.word` is what a reader sees. `stem` is the entry of the dictionary,
`language` is its language, `:custom` for the words you added. Matches never overlap and come in the order of the text.

### Censoring

```ruby
filter.censor('oh shit!')                                             # => "oh ****!"
filter.censor('oh shit!', with: '#')                                  # => "oh ####!"
filter.censor('oh shit!', with: '[censored]')                         # => "oh [censored]!"
filter.censor('oh shit!', with: ->(match) { "#{match.word[0]}..." })  # => "oh s...!"
```

One character takes the place of each character of the word, so the length stays; the spaces of a word written apart stay
too. Anything longer is put once instead of the word. In HTML it is put as it is: escape it yourself.

### HTML

```ruby
FoulWords.censor('<a href="/shit" title="shit">sh<b>i</b>t</a> &amp; co', html: true)
# => '<a href="/shit" title="shit">**<b>*</b>*</a> &amp; co'
```

Tags, attributes, comments, scripts and styles are left as they are. A word split by inline tags is found, words of
different blocks are not joined, an entity is one character. This is not a sanitizer: it does not make HTML safe.

In any text the addresses with `http://`, `https://`, `ftp://`, `www.` and the addresses of mail are skipped.

## How it reads a text

The text is split into words in one pass. A word is compared as it is written; another reading is tried only when the
word gives a reason for it:

| Trick | What is read | What guards ordinary words |
|---|---|---|
| look-alikes: `xyй`, `cyka` | letters of another script | a word wholly in Latin is compared with a short list only |
| transliteration: `blyat` | Latin letters by sound | the same short list, exceptions such as the names Huy and Hui |
| digits and signs: `sh1t`, `a$$` | `1` as i, `$` as s | not more digits than letters: A55 and 5s are not words |
| masks: `f**k` | `*`, `#`, `%` as any letter | inside a word, at least half of it visible |
| written apart: `f u c k` | three single letters and more | only single letters, and all of them make one word |
| a dot inside: `f.uck` | parts joined | one of the parts is a single letter, no capital after the dot |
| repeats: `fuuuck` | a run of a letter as one | whole words only |
| `ｆｕｃｋ`, accents, invisible characters | the plain letter | an accent stays where it makes another letter (`año`) |

A stem is found only with the prefixes and endings listed for it. That is why *страхую* is not foul though the letters
are there, and an unlisted compound is missed.

## Limits

It is a dictionary: it does not understand the text. Honest misses and false alarms:

- foul meaning in ordinary words (threats, hints, *сосать*);
- a word broken into parts of several letters (`ху й`, `бл ять`) and foul words glued after ordinary ones (`youfuck`);
- misspellings nobody listed (`хйу`, `fukc`), puns (`3.14здец`), emoji, a word masked by half and more (`п***а`, `f***`);
- the Latin words `huy`, `hui`, `eban`: they are names too;
- words that are ordinary in one meaning are found in both: `сука` of a dog, `лох` the plant, `dick` and `cock` outside the
  allowed phrases (*Moby Dick*, *Dick Cheney*), `pussy`, `retarded`, `поссала`; use `allow:` when it matters;
- a foul word of one language may be ordinary in another (`suka` in Indonesian): turn on only what you need;
- domains without `www.` or a scheme are read as text.

As a measure: on the forms of the Hunspell dictionaries (2.9 million Ukrainian, 1.2 million Russian words) and on 170
thousand English words the filter finds only words that are foul or rude in some meaning.

## Speed and memory

`ruby -Ilib benchmark/run.rb`, Ruby 4.0 without a JIT in Docker on a laptop, three languages, milliseconds of the processor:

| Text | `foul?` | `censor` | `censor`, HTML |
|---|---|---|---|
| a comment of 500 characters, Ukrainian | 0.65 | 0.67 | 0.82 |
| the same, English | 1.46 | 1.50 | 1.64 |
| 100 000 characters, three languages | 196 | 211 | 217 |
| 1 000 000 characters, three languages | 2 089 | 2 079 | 2 469 |

The dictionaries take about 410 KB for Ukrainian, Russian and English together, 1.8 MB for Polish. A language is read
at the first text of a filter that needs it (some tens of milliseconds, Polish 0.6 s); call `filter.foull?('')` when the
application boots to do it in advance.

## Languages

| Languages | Dictionaries |
|---|---|
| Ukrainian `uk`, Russian `ru`, English `en` | Ours: stems, exceptions, degrees, tables of tests. On by default. |
| Czech `cs`, Danish `da`, German `de`, Greek `el`, Spanish `es` and `es_419`, Finnish `fi`, French `fr`, Hungarian `hu`, Indonesian `id`, Italian `it`, Japanese `ja`, Korean `ko`, Dutch `nl`, Norwegian `no`, Polish `pl`, Portuguese `pt` and `pt_br`, Romanian `ro`, Swedish `sv`, Thai `th`, Turkish `tr` | Imported from [BadWords](https://github.com/FlacSy/badwords) (see [NOTICE](NOTICE)). **Nobody has proofread them.** Exact words without inflections or exceptions, all of them `:insult`. We removed what is plainly ordinary; expect false alarms and gaps. |

Japanese and Thai are written without spaces, so their entries are looked for inside the text.

### Adding a language

A language is a YAML file, in the gem or in your application:

```yaml
language: eo
name: Esperanto
script: latin             # latin, cyrillic, greek, or other
alphabet: ĉĝĥĵŝŭ          # letters with accents that are letters of their own; other accents are dropped
particles: a              # words of one letter, which may stand before a word written apart
prefixes:                 # classes of prefixes and endings, by name
  dir: el en for
endings:
  noun: o oj on ojn
stems:
  strong:
    - dir | merd | noun   # "prefixes | stem | endings": names of classes or the letters themselves
    - "| fek | *"         # "*": any ending
  mild:
    - "+ dir | pis | 0 o" # "+": only with a prefix; "0": no ending
words:
  insult: [aĉulo, stulta kapo, fuŝ*]   # exact words, phrases, beginnings
transliterated: {}        # as stems: what to look for in Latin letters when the script is another
allow:                    # ordinary words that the stems would catch; they hold for all the languages of a filter
  - formerdo
look_alikes:              # replaces the table of the script (data/alphabets): a letter and the signs that look like it
  o: "0"
```

```ruby
FoulWords.register('config/foul_words/eo.yml')   # => :eo, the name of the file
FoulWords::Filter.new(languages: %i[en eo])
```

A file with the code of a language of the gem replaces it. A pull request with a language needs a table of words to find
and one, no shorter, of ordinary words and names not to touch: see `spec/languages`.

## False alarms and misses

Open an issue with the word, a sentence with it, the language and what `FoulWords.matches` returns. Meanwhile add the word
to `allow:` or `words:`.

## What is stable

The public API of version 1: `FoulWords.foul?`, `.matches`, `.censor`, `.languages`, `.register`, `.default`;
`FoulWords::Filter` with the methods and options above; the attributes of `FoulWords::Match`; the errors `FoulWords::Error`
and `FoulWords::UnknownLanguage`; the format of a language file. Other classes are internal. The dictionaries change: the
words found may differ between minor versions.

## Development

```sh
bundle install
bundle exec rspec
bundle exec rubocop
ruby -Ilib benchmark/run.rb
```

## Licence

[MIT](LICENSE), Aivora Labs. The imported lists keep the notices of their authors (MIT and CC BY 4.0): [NOTICE](NOTICE).
