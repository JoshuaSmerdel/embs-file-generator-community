# eMBS File Generator

A local macOS app for generating the previous Monday–Sunday eMBS billing file. The universal app runs on Intel and Apple silicon Macs with macOS 13 or later.

This is an independent tool for a specific Ohio DODD eMBS workflow. It creates one record per day for the previous Monday through Sunday using the same billing settings for all seven days. Use it only for weeks that fit that pattern. Review the service dates and billing details before submitting the file through your usual process.

## Get started

1. Download the Mac ZIP from [Releases](https://github.com/JoshuaSmerdel/embs-file-generator-community/releases), unzip it, and open **eMBS File Generator.app**. The ZIP build uses an ad-hoc signature. If macOS blocks it, you can build and run the app locally using the instructions below.
2. Open **Settings** and enter the Medicaid number, last-name prefix, first initial, contract number, service code, units, group size, county, UCR, and staff size from your billing records. Enter an email recipient if you use the email feature. The billing fields start blank. Settings are saved in macOS preferences on your Mac.
3. Check the service period and click **Generate** to preview the seven records and the filename.
4. Click **Save…** and choose a folder. Keep the proposed filename.
5. To create an email draft, click **Email…** and review it in your mail app. If the macOS sharing service cannot attach the file, the generator saves it, selects it in Finder, and opens a draft so you can attach it yourself.

The app uses Eastern time for the service period, Field 02, and filename date. A single CRLF terminates each of the seven 75-byte ASCII records. The file is 539 bytes with no empty record or byte-order mark. Each service day supplies its own month and year, including weeks spanning two months or years. The generated file is checked locally for record count, width, printable ASCII, and line endings. Field widths and date formats follow the [Ohio DODD flat-file guide](https://embs.prodapps.dodd.ohio.gov/UserGuides/eMBS_Uploading_Flat_Files.pdf).

## Build from source

Clone this repository and open its folder in Terminal. Install a recent Xcode or Xcode Command Line Tools with Swift 5.9 or later.

```sh
./test.sh
./build-app.sh
open "dist/eMBS File Generator.app"
```

You can also open `Package.swift` in Xcode to browse and build the project. The build script creates the universal app bundle using the installed macOS SDK. No third-party dependencies or email credentials are required.

The tests use fictional settings to check the file format. The app keeps each user's settings local and does not submit claims.

## License

[MIT](LICENSE).
