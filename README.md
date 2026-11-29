# Acuyet — OpenHands for Android

Native Flutter client for [OpenHands Cloud](https://app.all-hands.dev).

## Fitur
- Login dengan API key OpenHands Cloud (disimpan di secure storage)
- Kunci biometrik (sidik jari/wajah)
- Daftar percakapan, buat percakapan baru (dengan repo opsional)
- Chat real-time dengan agent (Socket.IO), markdown, kartu aksi/observasi
- Notifikasi lokal saat agent selesai (saat aplikasi masih berjalan)
- Dark/light mode, animasi halus

## Build APK
Push ke `main` akan menjalankan GitHub Actions **Build APK**. Unduh APK dari tab *Actions → Artifacts* atau dari *Releases*.
Proyek `android/` dibuat otomatis di CI (`flutter create`) lalu dipatch oleh `tool/patch_android.sh`.

Build lokal:
```bash
flutter create --platforms=android --org com.acuyet --project-name acuyet .
bash tool/patch_android.sh
flutter pub get && flutter run
```

## Catatan
- Endpoint dan protokol socket mengikuti web OpenHands Cloud dan bisa berubah; beberapa fitur web (terminal interaktif, diff viewer, pemilih model) belum ada.
- APK release memakai debug signing. Untuk rilis Play Store, tambahkan keystore lewat GitHub Secrets.
- Push notification saat aplikasi tertutup membutuhkan Firebase + relay; saat ini notifikasi hanya lokal.
