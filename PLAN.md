# Piano — Slabs Preview (progetto «Lastre»)

## Ambiente verificato
- macOS 27.3, Xcode 27.3 (SDK macOS 27.3), Swift 6.4 — target di deploy macOS 26.0.
- Ghostscript 10.05.1 (`/opt/homebrew/bin/gs`), XcodeGen 2.49.1.
- `xcode-select` punta ai Command Line Tools: i comandi usano `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` (nessun `sudo`).

## Verifiche su Ghostscript (fatte sui file generati)
- `-sDEVICE=tiffsep` produce `base(Cyan).tif`, `base(Magenta).tif`, … e `base(<NomeSpot>).tif` col nome reale.
- Lastre in scala di grigi 8 bit, `BlackIsZero`: 0 = 100% inchiostro, 255 = niente.
- `tiffsep` è un device a separazioni: la sovrastampa è rispettata nativamente; `-dOverprint=/simulate` è accettato.
- `-dPrintSpotCMYK` stampa `%%SeparationColor: "Nome" 100% ink = c m y k CMYK` (scala 0…32760): è il colore alternativo calcolato dal tint transform del PDF.
- Sovrastampa vs foratura già distinguibili nei dati grezzi (Cyan sotto la fustella: 0 vs 255).

## Architettura
- `Packages/InspectionEngine` — Swift Package senza UI (Foundation, CoreGraphics, ImageIO):
  - `GhostscriptLocator` / `GhostscriptRenderer` (processo esterno, solo macOS, annullabile)
  - `GhostscriptOutputParser` (righe `%%SeparationColor`, nomi file delle lastre)
  - `Ink`, `Plate`, `PlateSet`, `PlateLoader` (TIFF → copertura 0…255)
  - `Compositor` (modello sottrattivo moltiplicativo, rendering per tasselli con passo, sovrapposizione TAC)
  - `Densitometer` (percentuali per inchiostro + TAC)
  - `OverprintAnalyzer` (euristica sui bordi: foratura / sovrastampa / indeterminato)
  - `RenderCache` (disco, chiave = file + data modifica + pagina + dpi)
  - Test con Swift Testing.
- App `Lastre` (SwiftUI, XcodeGen `project.yml`):
  - `DocumentGroup` + `ReferenceFileDocument` per PDF (apri, recenti, Dock, salvataggio).
  - `PDFView` (PDFKit) in `NSViewRepresentable`; sidebar miniature; toolbar di sistema (Liquid Glass).
  - Modalità ispezione: `NSScrollView` + `CATiledLayer` (1 px immagine = 1 px schermo al 100%), pannello lastre in `.inspector`.

## Passi
1. Fase 1 — visualizzatore: progetto, documento, miniature, modi di vista, zoom, ricerca, stampa, annotazioni, firma. Build + commit.
2. Fase 2 — motore + test, poi UI ispezione, densitometro, avviso foratura, TAC, cache, annullamento. Build + test + commit.
3. README, riepilogo.

## Stato (23/12/2026)
- Fase 1 e Fase 2 implementate; build Debug/Release ok, 31 test del motore verdi (`swift test`).
- Verifica visiva della UI non eseguita dallo sviluppo automatico (nessun permesso di registrazione schermo): da controllare a mano.
