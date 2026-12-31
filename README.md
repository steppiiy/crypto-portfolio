# Il mio Portfolio Crypto

App Android personale, scritta in Flutter e in italiano, per seguire il valore delle proprie criptovalute in **EUR o USD**. I prezzi arrivano dall'API pubblica di Binance. Sul telefono l'app si chiama **Crypto Portfolio**; il pacchetto è `it.steppiiy.cryptoportfolio`.

Versione attuale: **1.4.0** (`pubspec.yaml`: `1.4.0+2006`; l'APK arm64-v8a ha versionCode `4006`).

## Funzioni

- Holdings manuali: aggiunta, modifica ed eliminazione, cercando le coppie spot di Binance o inserendo la crypto a mano.
- Prezzi in EUR o USD, aggiornati all'apertura dell'app; la valuta scelta resta salvata. Se l'aggiornamento non riesce, resta visibile l'ultimo prezzo salvato.
- Prezzi molto piccoli mostrati con cifre significative sufficienti per le memecoin.
- Grafico del portafoglio su 24 ore, 7 giorni, 30 giorni, 3 mesi, 6 mesi e 1 anno, e grafico della singola crypto toccando un holding.
- Indirizzi osservati in sola lettura: Ethereum (ETH ed ERC-20, con filtro per i token senza prezzo), Arbitrum, Hyperliquid (spot e perpetual), HyperEVM (HYPE), Bitcoin e Solana.
- **Converti in manuale**: copia i saldi di un indirizzo, o di tutti, tra gli holdings manuali e smette di interrogare quell'indirizzo.
- **Compravendite**: registro di acquisti e vendite con costo medio, profitto realizzato e non realizzato. Le compravendite non modificano i saldi.
- **Simulazione prezzo**: mostra il valore della posizione e del portafoglio a un prezzo ipotetico.
- Esportazione e ripristino di un backup JSON contenente holdings, indirizzi, compravendite e valuta.

## Installazione e aggiornamenti con Obtainium

Il repository è **pubblico**: non serve un account GitHub né un token.

1. In Obtainium vai in **Aggiungi app** e incolla:
   `https://github.com/steppiiy/crypto-portfolio`
2. Aggiungi l'app e premi **Installa**. Concede a Obtainium il permesso di installare app se Android lo chiede.

Se hai già installato la 1.4.0 o successiva, Obtainium la aggiorna **senza disinstallarla**: i dati restano. Se usi una versione precedente alla 1.4.0, segui la migrazione qui sotto. Se Android segnala un conflitto di firma, non disinstallare l'app prima di aver esportato un backup.

La release contiene un solo APK, `crypto-portfolio-1.4.0-arm64-v8a.apk`, per telefoni Android a 64 bit (arm64-v8a). In alternativa puoi scaricarlo dalla pagina [Releases](https://github.com/steppiiy/crypto-portfolio/releases).

Le release usano i tag `v1.4.0`, `v1.4.1`, … e i file `crypto-portfolio-<versione>-arm64-v8a.apk`.

## Migrazione da una versione precedente alla 1.4.0

Dalla versione 1.4.0 il pacchetto Android è cambiato in `it.steppiiy.cryptoportfolio`. Android installa quindi la nuova versione come **app separata**, accanto a quella vecchia, con lo stesso nome **Crypto Portfolio**. Il formato del backup JSON non è cambiato.

1. **Fai un backup nella vecchia app.** Apri la vecchia app, tocca il menu **⋮** (**Altro**) → **Esporta backup** e salva il file JSON, per esempio nella cartella Download. Controlla che compaia "Backup salvato.". Il backup contiene holdings, indirizzi osservati, compravendite e valuta; conserva il file in un posto sicuro perché contiene dati personali.
2. **Installa la nuova app con Obtainium.** Apri Obtainium → **Aggiungi app**, incolla https://github.com/steppiiy/crypto-portfolio e premi **Installa**. Il repository è pubblico, quindi non serve un token GitHub.
3. **Importa il backup nella nuova app.** Apri la nuova app (all'inizio il portafoglio è vuoto), tocca **⋮** → **Ripristina backup**, scegli il file JSON salvato e conferma con **Ripristina**. Controlla holdings, indirizzi, compravendite e valuta.
4. **Disinstalla la vecchia app.** Solo dopo aver verificato i dati nella nuova app, tieni premuta una delle due icone **Crypto Portfolio** e apri **Informazioni app**. Nelle informazioni controlla la versione (spesso nella sezione dei dettagli dell'app): la vecchia ha una versione fino alla 1.3.0, la nuova la 1.4.0 o successiva. Disinstalla quella vecchia. Dopo aver verificato di nuovo la nuova app puoi conservare o eliminare il file di backup.

## Privacy

- Nessun account, nessuna chiave API personale, nessun tracker.
- I dati del portafoglio sono salvati solo sul telefono.
- L'app chiede il permesso Internet per leggere i prezzi da Binance (`data-api.binance.vision`) e i saldi dagli endpoint blockchain pubblici (nodi RPC, Blockscout, Ethplorer, Solana RPC, Mempool.space e relative riserve, Hyperliquid). Questi servizi vedono l'indirizzo IP e, quando leggi un saldo, l'indirizzo pubblico osservato.
- Gli indirizzi osservati servono solo a leggere i saldi. Non inserire mai seed phrase o chiavi private.
- Il backup JSON contiene dati personali: conservalo in un posto sicuro e non caricarlo in questo repository.

## Compilare con la stessa chiave

Requisiti: Flutter 3.35.5 (Dart 3.9.2), JDK 17 e Android SDK (platform 36).

L'APK è firmato con la chiave di debug originale del computer su cui è stata creata l'app, la stessa che firma anche Utilità FVG. Per aggiornare l'app installata devi usare **sempre quella chiave**. Il file si trova nel repository privato [`steppiiy/recap-bot-grok`](https://github.com/steppiiy/recap-bot-grok), in `segreti/emergenze-fvg-app-keys/debug.keystore`. Non copiarlo in questo repository.

SHA-256 del certificato:

```text
2df2f78626e857299ccc9ae54aecabe39d163a5e5280b5737306a293f6417093
```

Scarica la chiave su un computer Linux (con GitHub CLI autenticato):

```bash
mkdir -p ~/.android
umask 077
gh api repos/steppiiy/recap-bot-grok/contents/segreti/emergenze-fvg-app-keys/debug.keystore \
  -H "Accept: application/vnd.github.raw" > ~/.android/crypto-signing.keystore
```

Poi indica il percorso assoluto del keystore con `export CRYPTO_PORTFOLIO_KEYSTORE="$HOME/.android/crypto-signing.keystore"`. In alternativa copia il file in `~/.android/debug.keystore` (conservando prima un'eventuale chiave diversa già presente). Puoi tenere il file in qualsiasi altro percorso fuori dal progetto e impostare `export CRYPTO_PORTFOLIO_KEYSTORE=/percorso/assoluto/debug.keystore`. L'alias e la password sono quelli standard dei keystore di debug Android (`androiddebugkey` / `android`).

Le build release, debug e profile usano questa chiave. Se manca o il certificato è diverso, Gradle interrompe la build invece di creare un APK che non si potrebbe installare sopra l'app esistente.

```bash
git clone https://github.com/steppiiy/crypto-portfolio.git
cd crypto-portfolio
flutter pub get
flutter analyze
flutter test
flutter build apk --release --split-per-abi --target-platform android-arm64
```

L'APK si trova in `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk`. Per un APK universale, più grande, usa `flutter build apk --release`, che crea `build/app/outputs/flutter-apk/app-release.apk`. Negli APK divisi per ABI, Flutter somma un valore fisso al numero di build: per arm64-v8a somma 2000, quindi `1.4.0+2006` diventa versionCode `4006`. Continua a pubblicare APK arm64 divisi per mantenere coerente la numerazione.

Verifica la firma prima di pubblicare:

```bash
apksigner verify --print-certs build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

Per una nuova release aggiorna `version` in `pubspec.yaml`, aumentando sia la versione sia il numero dopo `+` (per esempio `1.4.1+2007`), salva e invia le modifiche, poi:

```bash
cp build/app/outputs/flutter-apk/app-arm64-v8a-release.apk build/crypto-portfolio-1.4.1-arm64-v8a.apk
gh release create v1.4.1 build/crypto-portfolio-1.4.1-arm64-v8a.apk --repo steppiiy/crypto-portfolio --title 1.4.1 --notes "Il mio Portfolio Crypto 1.4.1"
```


## Limiti noti

- **MYSTERY, TOKI e HOODRAT non hanno un prezzo su Binance.** Restano salvati nel portafoglio, ma senza valore, e sono esclusi dai grafici. Non c'è ancora una fonte alternativa, come i prezzi DEX.
- Il grafico del portafoglio usa le quantità attuali moltiplicate per i prezzi storici: non ricostruisce il portafoglio com'era in passato.
- Lo storico delle compravendite va inserito a mano: non viene importato dai wallet.
- I servizi pubblici di prezzi e blockchain possono avere limiti di richiesta, interruzioni o cambiare; i saldi degli indirizzi dipendono da questi servizi.

## Struttura del progetto

```text
lib/
  main.dart
  models/          modelli di holdings, indirizzi, compravendite e grafici
  services/        Binance, saldi blockchain, salvataggio locale e backup
  providers/       stato del portafoglio
  screens/         schermate
  widgets/         componenti dell'interfaccia e grafici
  format/          formattazione di prezzi e numeri
test/              test automatici
android/           progetto Android e configurazione della firma
```

## Licenza

Codice per uso personale. Modifica liberamente.
