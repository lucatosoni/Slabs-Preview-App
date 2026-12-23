# Slabs Preview

**Slabs Preview** è un visualizzatore PDF nativo per Mac in stile Anteprima, con in più una modalità di **ispezione di stampa**: un'alternativa libera all'"Anteprima output" di Adobe Acrobat.

Il caso d'uso tipico è un PDF di packaging con una fustella su un colore spot. Spegni la lastra della fustella e vedi subito due cose:

- se la fustella è **in sovrastampa**: sotto la grafica resta intatta;
- se è **in foratura** (knockout): sotto appare un buco bianco.

Vedi anche se ogni colore spot esce come **lastra separata**, con il suo nome reale, invece di essere convertito in quadricromia.

> **Avvertenza.** Slabs Preview è uno strumento di controllo. Non sostituisce la prova colore certificata, il preflight dello stampatore né l'approvazione dell'impianto da parte di chi stampa. Il software è fornito «così com'è», senza garanzie (vedi la [licenza](LICENSE), sezioni 15 e 16): ogni decisione di stampa resta di chi la prende.

## Funzioni

### Visualizzatore
- Una finestra per documento, con le miniature nella sidebar e una toolbar essenziale (Liquid Glass, macOS 26).
- Apertura da File › Apri, dalle Recenti, trascinando i PDF sulla finestra o sull'icona nel Dock.
- Modalità di vista: pagina singola, continua, due pagine affiancate e spread (la prima pagina da sola). Menu *Vista PDF*, da ⌥⌘1 a ⌥⌘4.
- Zoom (⌘+ e ⌘−), dimensioni reali (⌘0), adatta alla pagina (⌘9) e adatta alla larghezza (⌘8).
- Annotazioni, salvate nel PDF con ⌘S:
  - **Evidenziatore**: seleziona il testo con lo strumento attivo.
  - **Nota** e **Testo**: fai clic sulla pagina.
  - **Firma**: disegnala una volta trascinando sul trackpad. Viene salvata e riusata con un clic.
  - Per eliminare un'annotazione usa il menu contestuale *Elimina annotazione*. Annulla e Ripristina funzionano.
- Ricerca testo dal campo nella toolbar, con risultato successivo e precedente (⌘G e ⇧⌘G).
- Navigazione tra le pagine (menu *Vai*) e stampa (⌘P).

### Ispezione di stampa
- Il pulsante **Ispeziona** (⇧⌘I) renderizza la pagina corrente con Ghostscript, device `tiffsep`. Ottieni una lastra a 8 bit per ogni inchiostro: C, M, Y, K e ogni spot con il suo nome reale.
- Risoluzione: 150, 300 (predefinita) o 600 dpi.
- **Nessun downscale**: al 100% (pulsante **1:1**) un pixel renderizzato corrisponde a un pixel dello schermo. La vista è a tasselli (`CATiledLayer`) e regge pagine grandi. Quando riduci lo zoom usa una piramide di livelli mediati, così anche le linee sottili della fustella restano visibili.
- **Pannello lastre**: per ogni inchiostro mostra il campione di colore, il nome, il tipo e la copertura della pagina, con una casella per mostrarlo o nasconderlo. Dal menu contestuale c'è *Mostra solo questa*. Il composito si ricalcola subito nell'app, senza rilanciare Ghostscript.
- Colore degli spot: è il colore alternativo definito nel PDF, letto da Ghostscript con `-dPrintSpotCMYK`. Se manca, l'app usa un verde di riferimento e lo segnala con un triangolo arancione.
- **Avviso di foratura**: per ogni spot l'app indica se è in sovrastampa, in foratura, misto o non determinabile. Per la foratura mostra un riquadro arancione: «Attenzione: l'oggetto spot «Fustella» è in foratura, non in sovrastampa».
- **Densitometro**: passando il mouse vedi la percentuale di ogni inchiostro, la posizione in mm e la copertura totale (TAC). Il TAC diventa rosso oltre il limite.
- **Evidenziazione TAC**: colora di magenta le aree oltre il limite impostato (predefinito 300%).
- Il rendering avviene in background, con l'avanzamento visibile e il pulsante *Annulla* (⌘.). I risultati restano in cache su disco, divisi per file, pagina e risoluzione. La cache si invalida quando il PDF cambia.

## Installazione dal pacchetto

Dalla pagina *Releases* del repository scarica `Slabs-Preview-<versione>-macOS.dmg`, oppure lo `.zip`. Poi:

1. Apri il DMG e trascina **Slabs Preview** nella cartella Applicazioni.
2. Installa Ghostscript, che serve per l'ispezione: `brew install ghostscript`.
3. Apri l'app. È universale: gira sia su Apple silicon sia su Intel.

L'app non è firmata con un certificato Apple Developer né notarizzata: ha solo una firma locale (ad hoc). Al primo avvio macOS la blocca. Per sbloccarla:

- apri **Impostazioni di Sistema › Privacy e sicurezza** e, in fondo, premi **Apri comunque** accanto a «Slabs Preview»;
- oppure, da Terminale, rimuovi la quarantena: `xattr -dr com.apple.quarantine "/Applications/Slabs Preview.app"`.

Basta farlo una volta.

## Requisiti

- macOS 26 o successivo.
- Xcode 26 o successivo. Sviluppato con Xcode 27.3.
- [Homebrew](https://brew.sh) con:
  - **Ghostscript**: `brew install ghostscript`. Testato con la versione 10.05.1.
  - **XcodeGen** (`brew install xcodegen`), solo per generare il progetto Xcode.

Per l'app Ghostscript è in `/opt/homebrew/bin/gs` o in `/usr/local/bin/gs`. Puoi indicare un altro percorso in **Slabs Preview › Impostazioni › Ispezione**. Se `gs` manca, l'app lo dice e mostra il comando per installarlo.

## Compilazione

Il progetto Xcode viene generato da `project.yml` con XcodeGen e non è nel repository.

```sh
xcodegen generate

# Se xcode-select punta ai Command Line Tools, indica Xcode così (non serve sudo):
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer

xcodebuild -project Lastre.xcodeproj -scheme Lastre -configuration Release \
           -derivedDataPath build/DerivedData build
open "build/DerivedData/Build/Products/Release/Slabs Preview.app"
```

In alternativa apri `Lastre.xcodeproj` in Xcode e premi ⌘R.

### Pacchetto per una release

```sh
./scripts/package.sh
```

Lo script genera il progetto e compila una Release universale (arm64 + x86_64). In `dist/`, che git ignora, produce:

- `Slabs-Preview-<versione>-macOS.dmg`, con il collegamento ad Applicazioni;
- `Slabs-Preview-<versione>-macOS.zip`;
- `SHA256SUMS.txt`, con i checksum dei due file.

La versione viene da `MARKETING_VERSION` in `project.yml`.

### Test

I test del motore usano Swift Testing e girano dalla cartella del pacchetto:

```sh
swift test --package-path Packages/InspectionEngine
```

Coprono:
- il parsing dell'output di Ghostscript e dei nomi dei file;
- l'elenco delle lastre;
- la composizione;
- il densitometro;
- l'analisi di sovrastampa;
- la cache;
- l'annullamento del rendering;
- i test di integrazione con `gs` sui PDF generati.

Il test principale è `overprintAndKnockoutDifferWhenFustellaIsHidden`: verifica che, nascondendo la lastra «Fustella», la versione in sovrastampa mostri il ciano sotto e quella in foratura un buco bianco.

Se `gs` non è installato, i test di integrazione vengono saltati.

Nota: `xcodebuild test` può restare bloccato quando il progetto sta in una cartella protetta da macOS, come Scrivania o Documenti. Il runner dei test chiede il permesso di accesso ai file. Usa `swift test`, oppure concedi il permesso quando macOS lo chiede.

### File di prova

`TestFiles/generate.sh` rigenera con Ghostscript i PDF di prova:

| File | Contenuto |
|---|---|
| `fustella_overprint.pdf` | grafica CMYK + fustella sullo spot «Fustella», **in sovrastampa** |
| `fustella_knockout.pdf` | lo stesso file, con la fustella **in foratura** |
| `two_spots.pdf` | quadricromia + «Spot Rosso» (in foratura) + «Vernice» (in sovrastampa) |
| `multipage.pdf` | 7 pagine, per provare lo spread, le miniature e la ricerca |

I PDF di stampa reali vanno in `TestFiles/reali/`. Questa cartella è esclusa da git, perché i file dei clienti di solito non vanno pubblicati.

## Come usare l'ispezione

1. Apri il PDF e vai alla pagina da controllare.
2. Premi **Ispeziona** nella toolbar (⇧⌘I). La prima volta Ghostscript impiega da qualche istante a qualche secondo; dopo, la pagina arriva dalla cache.
3. Nel pannello *Lastre* togli la spunta alla lastra della fustella (o di un altro spot):
   - se la grafica sotto resta intatta, la fustella è in **sovrastampa**;
   - se compare un buco bianco con la forma della fustella, è in **foratura**.
4. Controlla la sezione *Sovrastampa* del pannello: riassume per ogni spot il risultato del rilevamento automatico.
5. Verifica che ogni colore spot compaia come lastra a sé. Se manca e il colore è finito nelle lastre C, M, Y e K, lo spot è stato convertito in quadricromia.
6. Passa il mouse sull'immagine per leggere le percentuali. Attiva *Evidenzia TAC* per vedere le zone oltre il limite.
7. Usa **1:1** per vedere i pixel reali e il pulsante con le frecce per adattare la pagina alla finestra. Il pinch del trackpad funziona.

## Architettura

Il nome dell'app è **Slabs Preview**. Il progetto, il target, lo schema e il modulo Swift si chiamano ancora `Lastre`, e il bundle id resta `org.lastre.Lastre`, così impostazioni, firma salvata e cache restano valide.

```
Lastre/                         App SwiftUI (macOS), prodotto «Slabs Preview.app»
  App/                          entry point, menu
  Document/                     ReferenceFileDocument per i PDF
  Viewer/                       PDFView, miniature, toolbar, finestra
  Annotations/                  firma e inserimento testo
  Inspection/                   modello, canvas a tasselli, pannello lastre
  Settings/                     impostazioni
  AppIcon.icon                  icona Liquid Glass (Icon Composer: livelli SVG + icon.json)
Packages/InspectionEngine/      Swift Package senza UI
  Ghostscript.swift             ricerca di gs, argomenti tiffsep, processo annullabile (solo macOS)
  GhostscriptOutputParser.swift %%SeparationColor e nomi file delle lastre
  Plate.swift, PlateLoader.swift lastre (copertura 0…255) e piramide di livelli
  Compositor.swift              composito sottrattivo, tasselli, evidenziazione TAC
  Densitometer.swift            percentuali per inchiostro e TAC
  OverprintAnalyzer.swift       euristica foratura/sovrastampa
  RenderCache.swift             cache su disco
  InspectionPipeline.swift      render → caricamento → analisi
TestFiles/                      generatore e PDF di prova
project.yml                     progetto XcodeGen
scripts/package.sh              pacchetto DMG/ZIP per le release
```

- **Motore separato**: `InspectionEngine` usa solo Foundation, CoreGraphics, ImageIO e CryptoKit, e dichiara anche la piattaforma iOS 26. Così potrà essere riusato in una futura versione per iPhone. Su iOS non si possono lanciare processi: lì Ghostscript andrà integrato come libreria, o il rendering andrà fatto altrove. La parte che lancia `gs` (`GhostscriptRunner` e `InspectionPipeline`) è compilata solo su macOS. Tutto il resto (lastre, composizione, densitometro, analisi, cache) è indipendente dalla piattaforma. La versione per iPhone non è implementata.
- **Ghostscript come processo esterno**: nessun linking. Gli argomenti sono:

  ```
  -sDEVICE=tiffsep -r<dpi> -dFirstPage=N -dLastPage=N -dOverprint=/simulate -dPrintSpotCMYK -dMaxSpots=58 -dUseCropBox -dSAFER
  ```

  `tiffsep` è un device a separazioni e rispetta la sovrastampa in modo nativo; `-dOverprint=/simulate` è comunque esplicito. Le righe `%%SeparationColor` arrivano su stderr. I nomi di file con `/` o `:` vengono codificati da Ghostscript (`%2F`, `%3A`) e decodificati dall'app.
- **Nessuna dipendenza di terze parti** oltre a Ghostscript.
- **App Sandbox disattivata**: per ora serve per lanciare `gs` da Homebrew. Per una distribuzione sandboxed bisognerà includere Ghostscript nel bundle o usare un helper XPC.
- Il motore è compilato con `-O` anche in Debug (flag nel `Package.swift`): i cicli per pixel non ottimizzati sono circa 50 volte più lenti.

Prestazioni misurate su un M-series, pagina di 70×49 cm a 300 dpi (8333×5833 px, 5 lastre):

| Operazione | Tempo |
|---|---|
| Ghostscript | circa 1,9 s |
| Caricamento lastre e piramide | circa 0,6 s |
| Analisi della sovrastampa | circa 0,08 s |
| Un tassello 512×512 | circa 5 ms |

Il benchmark si esegue con:

```sh
LASTRE_BENCH_DIR=<cartella output tiffsep> swift test -c release --package-path Packages/InspectionEngine --filter Benchmark
```

## Limiti noti

- **L'ispezione usa il file su disco.** Le modifiche non salvate, comprese le annotazioni, non entrano nel rendering.
- **Salvare le annotazioni riscrive il PDF con PDFKit.** Per i file destinati alla stampa conviene annotare una copia (File › Duplica), non l'originale da mandare in macchina.
- **I colori a schermo seguono un modello sottrattivo semplificato**, senza profili ICC. Servono a riconoscere gli inchiostri, non sono una prova colore. Le percentuali del densitometro invece sono quelle esatte delle lastre.
- **Il rilevamento della foratura è euristico.** L'app confronta la quadricromia appena dentro e appena fuori dal bordo di ogni oggetto spot:
  - sulla carta bianca non può decidere e mostra «non determinabile»;
  - con il trapping, o con una grafica che finisce proprio sul bordo dello spot, può indicare «misto»;
  - considera solo C, M, Y e K sotto lo spot, non uno spot sopra un altro spot.

  La prova definitiva resta spegnere la lastra.
- **Massimo 58 colori spot per pagina**, il limite di Ghostscript.
- **Memoria**: circa 1,33 byte per pixel per lastra. Una pagina di 70×49 cm a 600 dpi occupa circa 260 MB per lastra. La cache in memoria tiene le ultime 4 pagine; quella su disco si svuota dalle Impostazioni.
- I PDF protetti da password non sono supportati.
- La firma si disegna con clic e trascinamento sul trackpad o sul mouse. Non c'è il tracciamento con il dito senza clic come in Anteprima.

## Licenza

© 2026 Luca Tosoni.

Distribuito sotto licenza [GNU AGPL-3.0](LICENSE), compatibile con Ghostscript, anch'esso distribuito sotto AGPL. Ghostscript non è incluso: viene usato come programma esterno installato dall'utente.
