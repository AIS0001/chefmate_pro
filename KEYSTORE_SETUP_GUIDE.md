# ChefMate POS - Keystore Setup Guide

## ⚠️ Important: Create New Keystore for ChefMate POS

You currently have an old `upload-keystore.jks` which is the **NightPulse key**. For ChefMate POS, you need a **separate new keystore**.

---

## 🔑 Step 1: Generate New Keystore

### Prerequisites
- Java JDK installed (not just JRE)
- Access to command line/terminal
- ~5 minutes

### Commands to Generate Keystore

Choose ONE method:

#### Method A: Using Command Prompt/PowerShell
```powershell
# Open Command Prompt or PowerShell and run:
keytool -genkey -v -keystore chefmate-keystore.jks `
  -keyalg RSA `
  -keysize 2048 `
  -validity 10950 `
  -alias chefmate_prod `
  -storepass ChefMate@2024 `
  -keypass ChefMate@2024 `
  -dname "CN=CloudNet Softwares,OU=ChefMate POS,O=CloudNet,L=Mumbai,ST=Maharashtra,C=IN"
```

#### Method B: Using Git Bash (If you have it installed)
```bash
keytool -genkey -v -keystore chefmate-keystore.jks \
  -keyalg RSA \
  -keysize 2048 \
  -validity 10950 \
  -alias chefmate_prod \
  -storepass ChefMate@2024 \
  -keypass ChefMate@2024 \
  -dname "CN=CloudNet Softwares,OU=ChefMate POS,O=CloudNet,L=Mumbai,ST=Maharashtra,C=IN"
```

#### Method C: Using Android Studio
1. Go to **Build** → **Generate Signed Bundle/APK**
2. Click **Create new**
3. Fill in details:
   - **Key store path:** `chefmate-keystore.jks`
   - **Key store password:** `ChefMate@2024`
   - **Key alias:** `chefmate_prod`
   - **Key password:** `ChefMate@2024`
   - **Validity (years):** 30
   - **Certificate details:**
     - First and Last Name: `CloudNet Softwares`
     - Organizational Unit: `ChefMate POS`
     - Organization: `CloudNet`
     - City/Locality: `Mumbai`
     - State/Province: `Maharashtra`
     - Country Code: `IN`
4. Click **Create**

### What to Expect
```
Generating 2,048 bit RSA key pair and self-signed certificate (SHA256withRSA) with a validity of 10,950 days
	for: CN=CloudNet Softwares, OU=ChefMate POS, O=CloudNet, L=Mumbai, ST=Maharashtra, C=IN
[Storing chefmate-keystore.jks]
✅ Certificate fingerprint (SHA-256): XX:XX:XX:XX:XX:XX:XX:XX:XX:XX:XX:XX:XX:XX:XX:XX
```

---

## 📋 Step 2: Verify Keystore

```powershell
keytool -list -v -keystore chefmate-keystore.jks -storepass ChefMate@2024
```

**Expected Output:**
```
Keystore type: JKS
Keystore provider: SUN

Your keystore contains 1 entry

Alias name: chefmate_prod
Creation date: Jun 19, 2026
Entry type: PrivateKeyEntry
Certificate fingerprint (SHA-256): ...
```

---

## 📁 Step 3: Place Keystore in Correct Location

```
F:\WORK\Development\chefmatePro2\chefmate_mobile\android\chefmate-keystore.jks
```

**DO NOT** put it in a public repository. Add to `.gitignore`:

```bash
# In android/.gitignore
chefmate-keystore.jks
key.properties
```

---

## 🔧 Step 4: Create key.properties File

**Location:** `android/key.properties`

**Contents:**
```properties
storeFile=chefmate-keystore.jks
storePassword=ChefMate@2024
keyPassword=ChefMate@2024
keyAlias=chefmate_prod
```

### ⚠️ Security Notes:
- **NEVER commit `key.properties` to git**
- **NEVER share the keystore file with anyone**
- **NEVER use weak passwords**
- Keep backups in a secure location

---

## 🚀 Step 5: Build with New Keystore

Once the keystore and `key.properties` are in place:

### Build Signed APK
```bash
cd F:\WORK\Development\chefmatePro2\chefmate_mobile
flutter clean
flutter pub get
flutter build apk --release
```

### Build Signed AAB (for Play Store)
```bash
flutter build appbundle --release
```

**Output Files:**
- APK: `build/app/outputs/flutter-apk/app-release.apk` (signed)
- AAB: `build/app/outputs/bundle/release/app-release.aab` (signed)

---

## ✅ Verification Checklist

- [ ] Keystore generated: `chefmate-keystore.jks`
- [ ] Keystore location: `android/chefmate-keystore.jks`
- [ ] `key.properties` created with correct passwords
- [ ] `key.properties` in `.gitignore`
- [ ] Keystore verified with keytool command
- [ ] APK/AAB signed and built successfully
- [ ] App installs and runs on device
- [ ] App displays as "ChefMate POS" when installed
- [ ] Package name shows as `com.cloudnet.chefmate`

---

## 📊 Keystore Information

| Field | Value |
|-------|-------|
| **Keystore File** | `chefmate-keystore.jks` |
| **Key Alias** | `chefmate_prod` |
| **Store Password** | `ChefMate@2024` |
| **Key Password** | `ChefMate@2024` |
| **Validity** | 10950 days (~30 years) |
| **Algorithm** | RSA 2048-bit |
| **Certificate Details** | CN=CloudNet Softwares, OU=ChefMate POS, O=CloudNet, L=Mumbai, ST=Maharashtra, C=IN |

---

## 🔐 Important Security Notes

### For Production:
1. **Backup the keystore file** in a secure location (not on GitHub)
2. **Keep passwords secure** - consider using environment variables
3. **Sign all future releases** with THIS keystore (same one)
4. **Never lose the keystore** - you cannot re-sign the app without it
5. **Rotate passwords periodically** if needed

### What Happens If You Lose the Keystore?
- ❌ Cannot update the app on Google Play Store
- ❌ Cannot release new versions
- ❌ Have to create a completely new app on Play Store
- ✅ Users cannot upgrade existing app

### Environment Variables (Optional, for extra security)
```powershell
$env:KEYSTORE_PASS = "ChefMate@2024"
$env:KEY_PASS = "ChefMate@2024"
```

---

## 🚀 Using with Google Play Console

### Uploading to Play Store:

1. **First Release (App Upload):**
   - Upload the signed AAB file
   - Google will generate key signatures
   - Save the upload keystore fingerprint

2. **Future Updates:**
   - Always use the SAME keystore
   - Build new APK/AAB with same key
   - Upload new versions
   - Users can seamlessly update

### Get Keystore Fingerprint for App Configuration:
```powershell
keytool -list -v -keystore chefmate-keystore.jks -storepass ChefMate@2024 | grep "Certificate fingerprint"
```

Example output:
```
Certificate fingerprint (SHA-1): 12:34:56:78:90:AB:CD:EF:12:34:56:78:90:AB:CD:EF:12:34:56:78
```

**Save this fingerprint** - you'll need it for some integrations (Firebase, etc.)

---

## 📝 Next Steps

1. ✅ Generate the keystore using one of the methods above
2. ✅ Verify with keytool command
3. ✅ Create `key.properties` file
4. ✅ Rebuild APK and AAB
5. ✅ Test on device
6. ✅ Upload AAB to Google Play Console
7. ✅ Monitor first release

---

## 🆘 Troubleshooting

### "keytool not found"
- Ensure Java JDK is installed (not just JRE)
- Add Java to PATH: `C:\Program Files\Java\jdk-XX\bin`
- Restart terminal after adding to PATH

### "Invalid keystore format"
- Ensure password is correct
- File is actually a JKS file

### "key.properties not found"
- File must be at: `android/key.properties`
- Check spelling and location

### "Keystore was tampered with, or password was incorrect"
- Check password is exactly correct (case-sensitive)
- Verify keystore file exists

---

## 💡 Best Practices

✅ **DO:**
- Keep keystore in a safe location
- Back up keystore file
- Use strong, unique passwords
- Sign all versions with same key
- Store keystore path in env variable

❌ **DON'T:**
- Commit keystore to git
- Share keystore with team members
- Use weak passwords
- Lose the keystore file
- Use different keystores for updates

---

**Generated:** June 19, 2026 | ChefMate POS v1.2.0
