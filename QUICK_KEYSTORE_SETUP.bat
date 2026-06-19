@echo off
REM ============================================================================
REM ChefMate POS - Quick Keystore Generation Script
REM ============================================================================
REM This script will generate a new keystore for ChefMate POS
REM Run this from Command Prompt in the android directory
REM ============================================================================

echo.
echo ============================================================================
echo    ChefMate POS - Keystore Generation
echo ============================================================================
echo.

REM Check if keytool is available
where keytool >nul 2>nul
if %errorlevel% neq 0 (
    echo ERROR: keytool not found in PATH
    echo.
    echo Please ensure Java JDK is installed and in your PATH
    echo Download Java JDK from: https://www.oracle.com/java/technologies/downloads/
    echo.
    pause
    exit /b 1
)

echo [1/3] Generating ChefMate POS Keystore...
echo.

REM Generate the keystore
keytool -genkey -v ^
    -keystore chefmate-keystore.jks ^
    -keyalg RSA ^
    -keysize 2048 ^
    -validity 10950 ^
    -alias chefmate_prod ^
    -storepass ChefMate@2024 ^
    -keypass ChefMate@2024 ^
    -dname "CN=CloudNet Softwares,OU=ChefMate POS,O=CloudNet,L=Mumbai,ST=Maharashtra,C=IN"

if %errorlevel% neq 0 (
    echo.
    echo ERROR: Failed to generate keystore
    pause
    exit /b 1
)

echo.
echo [2/3] Verifying keystore...
echo.

REM Verify the keystore
keytool -list -v -keystore chefmate-keystore.jks -storepass ChefMate@2024

if %errorlevel% neq 0 (
    echo.
    echo ERROR: Failed to verify keystore
    pause
    exit /b 1
)

echo.
echo [3/3] Creating key.properties file...
echo.

REM Create key.properties file
(
    echo storeFile=chefmate-keystore.jks
    echo storePassword=ChefMate@2024
    echo keyPassword=ChefMate@2024
    echo keyAlias=chefmate_prod
) > key.properties

echo ✓ key.properties created
echo.
echo ============================================================================
echo ✅ KEYSTORE SETUP COMPLETE
echo ============================================================================
echo.
echo Files created:
echo   - chefmate-keystore.jks  (in current directory)
echo   - key.properties         (in current directory)
echo.
echo IMPORTANT: Add to .gitignore
echo   chefmate-keystore.jks
echo   key.properties
echo.
echo Next steps:
echo   1. Copy chefmate-keystore.jks to: android/chefmate-keystore.jks
echo   2. Copy key.properties to: android/key.properties
echo   3. Run: flutter build apk --release
echo   4. Run: flutter build appbundle --release
echo.
echo Your new signed APK and AAB will be in:
echo   build/app/outputs/flutter-apk/app-release.apk
echo   build/app/outputs/bundle/release/app-release.aab
echo.
pause
