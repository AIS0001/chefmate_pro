# ChefMate Custom App Icon Setup Guide

## Overview
This guide will help you set up a custom app icon for the ChefMate POS mobile application that appears when installed on Android and iOS devices.

## Step 1: Create Your App Icon

### Option A: Use Online Icon Generator (Easiest)
1. Go to: https://www.appicon.co/ or https://www.icon-generator.com/
2. Upload or create a 1024x1024px PNG image for your ChefMate app
3. You can use an orange/gold color (#D97706) background with a restaurant/plate icon
4. Recommended design: 
   - Background: Orange (#D97706) or Gold (#FCD34D)
   - Icon: Plate/fork/spoon or chef hat symbol
   - Style: Modern, flat design

### Option B: Create Manually
If you want to design it yourself:
1. Create a square PNG image (1024x1024 pixels minimum)
2. Use the ChefMate brand colors:
   - Primary: Orange (#D97706)
   - Secondary: Gold (#FCD34D)
   - Text/Details: White (#FFFFFF)
3. Make it simple and recognizable at small sizes

### Option C: Use Design Software
Use tools like:
- Figma (free) - https://figma.com
- Adobe Express (free) - https://express.adobe.com
- Canva (free) - https://canva.com
- Inkscape (free, open-source) - https://inkscape.org

## Step 2: Save Icon File

1. Save your icon as PNG format with transparency support
2. Name it: `app_icon.png`
3. Size: 1024x1024 pixels (minimum)
4. Place it in: `assets/images/app_icon.png`

Example file structure:
```
chefmate_mobile/
├── assets/
│   └── images/
│       ├── nightpulse_logo.png (existing)
│       └── app_icon.png (NEW - your custom icon)
├── android/
├── ios/
└── pubspec.yaml
```

## Step 3: Generate Icons for All Platforms

### For Android & iOS:

1. Open terminal/command prompt
2. Navigate to your project root: `cd F:\WORK\Development\chefmatePro2\chefmate_mobile`
3. Get dependencies: `flutter pub get`
4. Generate icons:
   ```bash
   flutter pub run flutter_launcher_icons
   ```

This will automatically create icons in all required sizes for:
- **Android**: Different screen densities (ldpi, mdpi, hdpi, xhdpi, xxhdpi, xxxhdpi)
- **iOS**: Different sizes (120x120, 180x180, etc.)

## Step 4: Verify Icons Were Generated

### Android Icons Location:
```
android/app/src/main/res/
├── mipmap-ldpi/ic_launcher.png
├── mipmap-mdpi/ic_launcher.png
├── mipmap-hdpi/ic_launcher.png
├── mipmap-xhdpi/ic_launcher.png
├── mipmap-xxhdpi/ic_launcher.png
└── mipmap-xxxhdpi/ic_launcher.png
```

### iOS Icons Location:
```
ios/Runner/Assets.xcassets/AppIcon.appiconset/
├── Icon-App-20x20@1x.png
├── Icon-App-20x20@2x.png
├── Icon-App-20x20@3x.png
├── Icon-App-29x29@1x.png
├── Icon-App-29x29@2x.png
├── Icon-App-29x29@3x.png
├── Icon-App-40x40@1x.png
├── Icon-App-40x40@2x.png
├── Icon-App-40x40@3x.png
├── Icon-App-60x60@2x.png
├── Icon-App-60x60@3x.png
├── Icon-App-76x76@1x.png
├── Icon-App-76x76@2x.png
├── Icon-App-83.5x83.5@2x.png
└── Icon-App-1024x1024@1x.png
```

## Step 5: Build and Test

### For Android:
```bash
flutter clean
flutter pub get
flutter run
```

Then build APK:
```bash
flutter build apk --release
```

### For iOS:
```bash
flutter clean
flutter pub get
flutter run
```

Then build:
```bash
flutter build ios --release
```

## Step 6: Verify on Device

1. **Android**: 
   - Install the app
   - Icon will appear on home screen
   - Icon should match your custom design

2. **iOS**:
   - Build and run on device
   - Icon will appear on home screen
   - Icon should match your custom design

## Icon Design Tips

✓ **DO:**
- Use your brand colors (Orange #D97706, Gold #FCD34D)
- Keep it simple and recognizable
- Ensure it works at small sizes (as small as 40x40)
- Add padding/margins around the icon content
- Use high contrast colors for visibility
- Test on different background colors

✗ **DON'T:**
- Use too many colors or complex designs
- Put app name text in the icon
- Use gradients that don't scale well
- Make it too detailed for small sizes
- Use transparent background (use solid color)

## Recommended Icon Concepts for ChefMate

1. **Plate with Utensils**
   - Orange/Gold plate
   - White fork and knife
   - Modern, minimalist style

2. **Chef Hat**
   - White chef hat on orange background
   - Professional restaurant look

3. **Simplified "C" Logo**
   - Large "C" in white/gold
   - Orange background
   - Modern sans-serif font

4. **Bowl with Spoon**
   - Simple bowl outline
   - Spoon inside
   - Clean and professional

## Troubleshooting

### Icons not updating:
1. Run `flutter clean`
2. Delete build folders
3. Run `flutter pub get`
4. Re-run flutter_launcher_icons

### Icon looks blurry on device:
- Ensure source image is 1024x1024 or larger
- Make sure image is saved as PNG with good quality

### Icons not showing on Android:
- Check mipmap folders exist in android/app/src/main/res/
- Verify AndroidManifest.xml has correct icon reference

### Icons not showing on iOS:
- Check Assets.xcassets folder exists
- Verify Contents.json file in AppIcon.appiconset/

## Next Steps

1. Create your custom icon (1024x1024 PNG)
2. Save as `assets/images/app_icon.png`
3. Run `flutter pub run flutter_launcher_icons`
4. Build and test on device
5. Verify icon appears correctly

## Resources

- Flutter Launcher Icons Package: https://pub.dev/packages/flutter_launcher_icons
- Icon Design Best Practices: https://material.io/design/iconography
- Android Icon Guidelines: https://developer.android.com/guide/practices/ui_guidelines/icon_design_status_bar
- iOS App Icon Guidelines: https://developer.apple.com/design/human-interface-guidelines/app-icons
