# VidGrab

Application iOS (SwiftUI, iOS 15+) dyal telechargement dyal videos, mdiyyra l TrollStore (IPA ghir mwqe3).

## Chno kayn f l'app

- **Browser tab**: متصفح داخلي.ملي page كتحمل video (mp4 / mov / webm) كيبان زر عائم فيه عدد الفيديوهات، كتضغط عليه وكتختار شنو تحمل.
- **Downloads tab**: كتلصق lien مباشر (https://.../video.mp4)، كتشوف progress، كتشغل الفيديو، كتشاركو (Share = Save Video f Photos) ولا تمسحو.
- الملفات كتتحفظ f `Documents/Downloads` وكتبان f تطبيق **Files** (File Sharing مفعل).

## Chno ما كاينش (حدود)

- **YouTube**: ما كاينش. YouTube كيستعمل streams (blob / DASH) ماشي ملف mp4 مباشر، وتحميلو كيخالف شروط الاستعمال ديالو.
- **HLS (.m3u8) و DASH (.mpd)**: ما مدعومينش، غير الملفات المباشرة.
- **webm**: كيتحمل ولكن AVPlayer ما كيشغلوش، شاركو لتطبيق آخر (مثلا VLC).

## كيفاش تخرج IPA ب GitHub

1. صاوب repo جديد f GitHub وارفع هاد المشروع كامل (بما فيه `.github/workflows/build.yml`).
2. دخل لـ **Actions** > **Build IPA** > **Run workflow** (ولا غير `git push` لـ main كيبدا بوحدو).
3. ملي يسالي (حوالي 3 - 5 دقايق) حل run > **Artifacts** > حمل `VidGrab-ipa` (zip).
4. فك الـ zip، غادي تلقى `VidGrab.ipa`.
5. صيفطو لـ iPhone، حلو بـ **TrollStore** (Share > TrollStore) وضغط Install.

الـ IPA كيتبنى **بلا signing** (`CODE_SIGNING_ALLOWED=NO`) وهاد شي مزيان، حيت TrollStore هو اللي كيوقعو.

## Structure

```
project.yml                  # XcodeGen config (كيولد VidGrab.xcodeproj)
Sources/
  VidGrabApp.swift           # App + TabView
  DownloadManager.swift      # URLSession downloads
  DownloadsView.swift        # list, player, share
  BrowserView.swift          # WKWebView + video sniffer
.github/workflows/build.yml  # build IPA
```

## Ila bghiti tzid icon

Zid `Assets.xcassets/AppIcon.appiconset` f `Sources/` w XcodeGen ghadi ydirha tlqa'iyan.
