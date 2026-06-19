# ChefMate POS - Signing & Keystore Status Report

**Generated:** June 19, 2026  
**App:** ChefMate POS v1.2.0 (Build 3)

---

## 🔍 Current Status

### ❌ Problem Found
The project currently has:
- **Old Keystore:** `upload-keystore.jks` (NightPulse - SHOULD NOT be used)
- **No key.properties:** Builds are currently **UNSIGNED**
- **Package Name:** Just changed to `com.cloudnet.chefmate` ✅
- **App Name:** Just changed to `ChefMate POS` ✅

### ⚠️ Current Build Status
| Build | Status | Signing |
|-------|--------|---------|
| APK (app-release.apk) | ✅ Built | ❌ UNSIGNED |
| AAB (app-release.aab) | ✅ Built | ❌ UNSIGNED |

---

## 🚨 Important!

### If You Upload Unsigned APK to Play Store:
```
❌ Google Play Console REJECTION
❌ Cannot upload unsigned APK
❌ Need to sign before distribution
```

### If You Upload Old NightPulse Key:
```
⚠️ App shows as: NightPulse (old branding)
⚠️ Package conflicts with existing app
⚠️ Cannot update existing ChefMate entry
❌ WRONG KEY FOR NEW APP
```

---

## ✅ What You Need to Do

### Step 1: Generate ChefMate Keystore (⏱️ 5 minutes)
```powershell
keytool -genkey -v -keystore chefmate-keystore.jks `
  -keyalg RSA `
  -keysize 2048 `
  -validity 10950 `
  -alias chefmate_prod `
  -storepass ChefMate@2024 `
  -keypass ChefMate@2024 `
  -dname "CN=CloudNet Softwares,OU=ChefMate POS,O=CloudNet,L=Mumbai,ST=Maharashtra,C=IN"
```

**Location:** `android/chefmate-keystore.jks`

### Step 2: Create key.properties
**File:** `android/key.properties`
```properties
storeFile=chefmate-keystore.jks
storePassword=ChefMate@2024
keyPassword=ChefMate@2024
keyAlias=chefmate_prod
```

### Step 3: Add to .gitignore
```
# android/.gitignore
chefmate-keystore.jks
key.properties
```

### Step 4: Rebuild APK & AAB
```bash
flutter clean
flutter pub get
flutter build apk --release
flutter build appbundle --release
```

### Step 5: Verify Signing
```powershell
keytool -list -v -keystore android/chefmate-keystore.jks -storepass ChefMate@2024
```

---

## 📊 Files Status

| File | Current | Need |
|------|---------|------|
| `chefmate-keystore.jks` | ❌ Missing | ✅ Create NEW |
| `upload-keystore.jks` | ✅ Exists (Old NightPulse) | 🗑️ Delete/Archive |
| `key.properties` | ❌ Missing | ✅ Create |
| Package Name | ✅ `com.cloudnet.chefmate` | Already Done |
| App Label | ✅ `ChefMate POS` | Already Done |

---

## 📝 File Locations

```
F:\WORK\Development\chefmatePro2\chefmate_mobile\
├── android/
│   ├── chefmate-keystore.jks        ← CREATE THIS (NEW)
│   ├── key.properties               ← CREATE THIS (NEW)
│   ├── upload-keystore.jks          ← ARCHIVE THIS (OLD)
│   ├── app/
│   │   └── build.gradle.kts         ✅ Updated
│   └── app/src/main/
│       └── AndroidManifest.xml      ✅ Updated
├── build/
│   └── app/outputs/
│       ├── flutter-apk/
│       │   └── app-release.apk      (Currently UNSIGNED)
│       └── bundle/release/
│           └── app-release.aab      (Currently UNSIGNED)
└── ...
```

---

## 🔄 Workflow

```
1. Generate Keystore
   ↓
2. Create key.properties
   ↓
3. Add to .gitignore
   ↓
4. Rebuild (flutter build)
   ↓
5. Builds will be SIGNED
   ↓
6. Ready for Google Play Store
```

---

## 📋 Pre-Upload Checklist

Before uploading to Google Play Store:

- [ ] Keystore generated: `chefmate-keystore.jks`
- [ ] Keystore location: `android/chefmate-keystore.jks`
- [ ] `key.properties` created with correct values
- [ ] `key.properties` in `.gitignore`
- [ ] `key.properties` NOT committed to git
- [ ] `flutter build apk --release` succeeds
- [ ] `flutter build appbundle --release` succeeds
- [ ] APK file signed (verify with jarsigner)
- [ ] AAB file generated
- [ ] App installs on test device
- [ ] App displays "ChefMate POS"
- [ ] Package shows as `com.cloudnet.chefmate`
- [ ] All features work correctly

---

## 🔐 Security Reminders

### DO ✅
- Keep keystore file backed up in secure location
- Use strong passwords
- Add keystore to `.gitignore`
- Sign all future releases with THIS keystore
- Save fingerprint for reference

### DON'T ❌
- Commit `key.properties` to git
- Commit `chefmate-keystore.jks` to git
- Share keystore with team members
- Lose the keystore file
- Use different keystore for updates
- Push passwords to git

---

## 📞 Support

### Common Issues

**Q: keytool command not found?**
A: Ensure Java JDK is installed and in PATH. Not JRE, but JDK.

**Q: Can I reuse the old NightPulse key?**
A: No. Create a NEW keystore for ChefMate POS. Old key is for old app.

**Q: What if I lose the keystore?**
A: You cannot update the app on Play Store. You'd have to create a new app listing.

**Q: Can multiple people use the keystore?**
A: One person should manage it. Share only the signed APK/AAB, never the keystore.

**Q: How do I back up the keystore?**
A: Copy `chefmate-keystore.jks` to a secure external drive or encrypted cloud storage.

---

## 📄 Related Documentation

- 📖 [Full Keystore Setup Guide](KEYSTORE_SETUP_GUIDE.md)
- 📦 [Production Build Summary](PRODUCTION_BUILD_SUMMARY.md)
- 🔍 [API Comparison Analysis](API_COMPARISON_ANALYSIS.md)

---

## ✨ Next Actions

1. **RIGHT NOW:**
   - Follow KEYSTORE_SETUP_GUIDE.md to generate keystore
   - Create key.properties file
   - Add to .gitignore

2. **AFTER KEYSTORE SETUP:**
   - Run `flutter build apk --release`
   - Run `flutter build appbundle --release`
   - Verify signatures with keytool

3. **READY TO RELEASE:**
   - Upload AAB to Google Play Console
   - Monitor first release
   - Track crashes and reviews

---

**Status:** Ready to proceed once keystore is generated  
**ETA to complete:** ~15-20 minutes  
**Difficulty:** Easy

---

Generated by Claude Code  
Date: June 19, 2026
