# Leap Island

Lightweight native macOS Dynamic Island dashboard app, built with Swift and SwiftUI. A compact island sits at the notch (or top center) of your screen and expands into a live status view.

Leap Island on kevyt macOS-valikko, joka istuu MacBookin lovessa tai ulkoisen näytön yläreunassa. Pienessä kapselissa näkyy käynnissä olevat työt, valmistumiset ja hyväksyntää odottavat asiat. Klikkaus avaa lasisen paneelin: työn alla, hyväksyntä, valmiit ja yhteenveto.

[![CI](https://github.com/Viljolo/leap-island/actions/workflows/ci.yml/badge.svg)](https://github.com/Viljolo/leap-island/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-blue)
![Swift](https://img.shields.io/badge/Swift-5.9%2B-orange)

Julkinen repositorio: [github.com/Viljolo/leap-island](https://github.com/Viljolo/leap-island).

Sovelluksen tekninen nimi on AgentIsland. Käyttäjälle se on Leap Island.

## Features

- Native Swift/SwiftUI and AppKit, no external dependencies
- Lightweight `NSPanel` island at the notch / top center of the screen
- Collapsed and expanded states with smooth animations
- Dashboard for task and agent status, updated through a simple push interface
- Unit-tested core logic (`swift test`)
- Daily briefing (päiväbriiffi) in the island, from `~/.agent-island/briefing.json` or an HTTP JSON feed
- Draggable island that remembers its position, a near-black rounded panel, and an optional large resizable window

## Install

### Option 1: Download a release (easiest)

1. Download the latest `LeapIsland.zip` from [Releases](https://github.com/Viljolo/leap-island/releases).
2. Unzip, move `LeapIsland.app` to `/Applications` and open it.

### Option 2: Build from source

Requires macOS 13+ and Xcode / Swift 5.9+ (Xcode Command Line Tools are enough). If `swift` is missing:

```bash
xcode-select --install
```

```bash
git clone https://github.com/Viljolo/leap-island.git
cd leap-island
./build-app.sh && open LeapIsland.app
```

Dock-kuvaketta ei tule. Saari ilmestyy näytön yläreunaan, ja valikkoriville jää kapselikuvake. Ensimmäisellä avauksella demotila on päällä. Noin viiden sekunnin kuluttua yksi tehtävä valmistuu ja kapseli näyttää siitä viestin.

Jos macOS estää avaamisen, koska sovellus ei ole notarisoitu: Ctrl-klikkaa `LeapIsland.app`, valitse Avaa, ja vahvista. Paikallinen käännös on allekirjoitettu ad hoc -varmenteella.

Kehityskäännös ilman app-pakettia:

```bash
swift run AgentIsland
```

Kirjautumisen yhteydessä avaaminen toimii vain `LeapIsland.app`-paketista, ei `swift run` -prosessista.

Universaali binääri, jos molemmat arkkitehtuurit ovat asennettuna:

```bash
UNIVERSAL=1 ./build-app.sh
```

Run the tests:

```bash
swift test
./scripts/test-push-status.sh
```

## Miten saari käyttäytyy

- Kapseli on aina päällimmäisenä, kaikissa työpöydissä ja koko näytön tilassa.
- Lovellisella näytöllä kapseli alkaa keskellä loven kohdalla. Sitä voi raahata vapaasti; sijainti muistetaan. Palauta oletuspaikka valikosta tai yhteenvedosta.
- Hiiri suurentaa kapselia hieman, kun se ei ole kiinnitettynä raahauksella. Klikkaus avaa paneelin. Escape tai klikkaus paneelin ulkopuolella sulkee sen.
- Vasemman reunan kahvasta voi raahata. Nurkat ovat pyöreät ja tausta lähes musta.
- Valikosta tai paneelin painikkeesta saaren voi avata isoksi, muokattavan kokoiseksi ikkunaksi.
- Päiväbriiffi näkyy tiiviinä rivinä kapselissa ja laajempana Briiffi-välilehdellä.
- Vihreä piste ja luku ovat käynnissä olevat työt tai briiffin odottavat asiat. Keltainen piste on odottava hyväksyntä. Valmistuminen näkyy lyhyenä viestinä kapselissa.
- Valikkorivin kapselikuvakkeesta saa saaren auki, piiloon, isoon ikkunaan, asetuksiin tai lopetettua sovelluksen.

## Päiväbriiffi

Leap Island lukee päiväbriiffin tiedostosta `~/.agent-island/briefing.json`. Muoto on sama JSON kuin dashboardin `projektit.json` (kentät `generated_at`, `projects`, `bots`). Tiedostoa seurataan, ja se luetaan uudelleen 15 sekunnin välein, jotta aamun päivitys näkyy ilman sovelluksen uudelleenkäynnistystä.

Kirjoita briiffi atomisesti:

```bash
./scripts/push-briefing.sh /polku/projektit.json
```

Vaihtoehtoisesti voit asettaa HTTP-osoitteen yhteenvedosta. Osoite voi palauttaa joko tämän briiffi-JSONin tai Leap Islandin `state.json`-muodon. Konekohtaisen osoitteen voi jättää myös tiedostoon `~/.agent-island/config.json`:

```json
{ "feedURL": "https://example.com/api/data" }
```

`config.json` luetaan vain tällä koneella, eikä sitä kuulu viedä julkiseen repositorioon.

## Demo ja live

Yhteenvedossa on valinta **Demo** / **Live-syöte**.

Demo on muistissa. Hyväksy, Hylkää ja Kuittaa luetuksi päivittävät näkymän ja kirjoittavat päätöksen lokiin, mutta eivät lähetä verkkoon eivätkä ylikirjoita tilatiedostoa.

Live lukee kahta lähdettä. Viimeksi saapunut kelvollinen JSON voittaa.

1. Paikallinen päiväbriiffi `~/.agent-island/briefing.json` ja tilatiedosto `~/.agent-island/state.json`. Tiedostoja seurataan ja ne luetaan myös 15 sekunnin välein, jotta päivitys ei jää väliin.
2. HTTP JSON -osoite, jota kysytään oletuksena 15 sekunnin välein. Bearer-tunnus on valinnainen. Vastaus voi olla briiffi tai saaren tilajson.

Tyhjä osoite tarkoittaa, että HTTP on pois päältä. Tiedostoseurannan voi sammuttaa yhteenvedosta. Virheellinen syöte ei tyhjennä jo näkyviä tehtäviä.

Esimerkki paikallisesta osoitteesta, jonka voit liittää asetuksiin:

```text
http://127.0.0.1:8787/state.json
```

Tunnus tallentuu tämän Macin UserDefaults-asetuksiin avaimella `fi.leap.island.settings`. Sitä ei lähetä hyväksynnän webhookiin. Webhookin oma salaisuus kuuluu osoitteeseen, jos kohde sitä vaatii.

## JSON

Skeema on `state.schema.json`. Esimerkki on `sample-state.json`.

```json
{
  "updatedAt": "2026-12-03T08:00:00Z",
  "tasks": [
    {
      "id": "katsaus",
      "title": "Eduskunnan viikkokatsauksen luonnos",
      "agent": "Grok",
      "status": "running",
      "progress": 0.625,
      "startedAt": "2026-12-03T07:42:00Z",
      "url": "https://example.com/leap/katsaus"
    }
  ],
  "approvals": [
    {
      "id": "julkaisu",
      "title": "Julkaise ketju äänestystuloksista",
      "agent": "Minuutti",
      "detail": "Luonnos on valmis ja odottaa hyväksyntää.",
      "requestedAt": "2026-12-03T07:50:00Z",
      "status": "pending",
      "openUrl": "https://example.com/leap/julkaisu",
      "actionUrl": "https://example.com/hooks/approval"
    }
  ],
  "notices": [
    { "id": "huomio-1", "text": "Uusi muistio odottaa lukemista.", "level": "info" }
  ]
}
```

Tehtävän `status` on `running`, `completed` tai `failed`. Hyväksynnän `status` on `pending`, `approved` tai `rejected`. Sovellus hyväksyy myös aliaksia, esimerkiksi `in_progress`, `done` ja `waiting`. Avaimet `started_at` ja `action_url` kelpaavat camelCasen rinnalla. `notifications` kelpaa `notices`-listan aliakseksi.

`progress` on luku väliltä 0...1. Sen ulkopuolelle menevät arvot rajataan. `url` ja `openUrl` pitää olla `http` tai `https`, jotta Avaa-painike avaa ne. Ensimmäinen ladattu tila ei näytä vanhoja valmistumisia toastina. Sen jälkeen uusi valmistuminen, epäonnistuminen, odottava hyväksyntä tai uusi notice nostaa viestin.

Hyväksy ja Hylkää päivittävät paikallisen tilan heti. Jos `actionUrl` on asetettu, sovellus lähettää POST-pyynnön:

```json
{
  "id": "julkaisu",
  "decision": "approved",
  "at": "2026-12-03T10:15:00Z",
  "title": "Julkaise ketju äänestystuloksista"
}
```

Päätös kirjoitetaan myös rivi riviltä tiedostoon `~/.agent-island/decisions.log`. Live-tilassa sama päätös kirjoitetaan takaisin `state.json`-tiedostoon kanonisessa muodossa. Tuntemattomat kentät katoavat siitä kirjoituksesta.

## Pushing status to the island

```bash
./scripts/push-status.sh sample-state.json

./scripts/push-status.sh running \
  --id katsaus \
  --title "Eduskunnan viikkokatsauksen luonnos" \
  --agent Grok \
  --progress 0.4

./scripts/push-status.sh complete \
  --id katsaus \
  --summary "Luonnos on valmis luettavaksi."

./scripts/push-status.sh approval \
  --id julkaisu \
  --title "Julkaise ketju äänestystuloksista" \
  --agent Minuutti \
  --detail "Luonnos odottaa hyväksyntää." \
  --open-url "https://example.com/leap/julkaisu" \
  --action-url "https://example.com/hooks/approval"

./scripts/push-status.sh notice --text "Uusi muistio odottaa lukemista."

./scripts/push-status.sh show
```

Muut komennot: `fail`, `decide --id julkaisu --decision approved`, `read --id katsaus`. `--dir /polku` kirjoittaa muualle kuin kotihakemistoon. Komennot käyttävät Python 3:a, joka tulee macOS:n mukana.

n8n tai muu skripti voi kirjoittaa saman tiedoston itse. Kirjoita atomisesti: ensin väliaikaistiedosto, sitten `mv`. `push-status.sh` tekee sen valmiiksi.

You can also use the bundled smoke-test script:

```bash
./scripts/test-push-status.sh
```

## Architecture

- `Sources/IslandCore` on puhdas Foundation-moduuli: mallit, JSON, diff, hyväksyntä, demo, jousi ja ikkunan sijoittelu. Testit ovat `Tests/IslandCoreTests`.
- `Sources/AgentIsland` on macOS-sovellus. `NSPanel` kelluu valikkopalkin tasolla. SwiftUI piirtää kapselin ja paneelin. Laajennettu tausta on `NSVisualEffectView` materiaalilla `.ultraThinMaterial`.
- `NSStatusItem` on varakuvake valikkorivillä.
- `FileWatchFeed` käyttää `DispatchSource`-seurantaa hakemistolle ja tiedostolle. `HTTPPoller` kysyy osoitetta `URLSessionilla`.
- Käynnistys kirjautuessa käyttää `SMAppService`-rajapintaa macOS 13:ssa.
- Kolmannen osapuolen kirjastoja ei ole.

Paneelin välilehdet ovat Työn alla, Hyväksyntä, Valmiit ja Yhteenveto. Hyväksyntä tarjoaa painikkeet Hyväksy, Hylkää ja Avaa. Valmiit tarjoaa Kuittaa luetuksi ja Avaa.

## Contributing

Contributions are welcome.

1. Open an issue first for larger changes (use the bug report or feature request template).
2. Fork the repo, create a branch and make your change.
3. Run `swift test` and make sure `./build-app.sh` succeeds.
4. Open a pull request using the template; include a screenshot for UI changes.

## License

[MIT](LICENSE) © 2026 Ville-Juhani Karjalainen
