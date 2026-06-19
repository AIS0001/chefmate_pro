# Changelog

All notable changes to NightPulse Mobile POS app will be documented in this file.

## [1.2.0] - 2026-06-18

### Added
- ✨ **Add New Item Screen** - Complete item management with unit conversion (Simple, Multiple, Convertible)
- 🖼️ **Image Upload Support** - Upload and manage item images
- 🖨️ **Thermal Printer Support** - Goodcom GC printer integration for KOT and Invoice printing
- 📊 **Item Price List Printing** - Print thermal price list with all item details
- 🔐 **7-Day Session Persistence** - "Keep me logged in" checkbox for extended 7-day sessions
- 📱 **View All Items Button** - Navigate to item list from Add New Item screen
- 🎨 **Enhanced Account Dashboard** - Premium gradient backgrounds and improved UI styling
- 🖱️ **Icon-only GC KOT Button** - Optimized for small mobile terminals (no text overlap)

### Fixed
- 🔧 **Bill History Search Text** - Fixed white text visibility on light background (now black)
- 🔧 **Kyotee Dropdown Text** - Fixed invisible dropdown text for Kyotee commission page (now black)
- 🔧 **Thermal Printer Margins** - Removed currency symbols for better thermal printer compatibility
- 🔧 **Missing Item Pricing** - Fixed fallback logic to show item prices when unit data unavailable
- 🔧 **PDF Page Format Error** - Fixed infinite height error in thermal price list PDF generation

### Changed
- 📱 **UI Optimization** - Improved layout for small mobile POS terminals
- 🔤 **Font Rendering** - Better text styling for readability on compact screens
- 🖨️ **Print Output** - English-only thermal printing for better compatibility

### Technical
- 🛠️ Updated Kotlin Gradle Plugin configuration for better build compatibility
- 📦 Flutter app compiled successfully with updated dependencies
- 🎯 Improved ESC/POS raw data handling for thermal printers

---

## [1.1.0] - 2026-06-10

### Added
- 🍽️ **POS System** - Complete point of sale screen with table selection
- 💳 **Bill Management** - Bill history, check bill, and day close screens
- 👥 **Kyotee Commission** - Commission tracking and reporting
- 📊 **Sales Reports** - Comprehensive sales analytics and reports
- 🖨️ **Printer Settings** - Thermal printer configuration screen
- 👤 **Profile Management** - User profile editing and account settings

### Fixed
- 🔧 **Initial Build Issues** - Resolved compilation errors
- 🔧 **API Integration** - Fixed authentication and data fetching

---

## [1.0.0] - 2026-05-01

### Added
- 🚀 **Initial Release** - NightPulse POS Mobile App
- 🔐 **Authentication** - Login screen with session management
- 🏪 **Cashier Dashboard** - Main dashboard for cashier operations
- 🔧 **Printer Settings** - Basic printer configuration
- 📱 **Responsive UI** - Mobile-optimized interface

---

## Version History

| Version | Build | Date | Status |
|---------|-------|------|--------|
| 1.2.0 | 3 | 2026-06-18 | Current |
| 1.1.0 | 2 | 2026-06-10 | Previous |
| 1.0.0 | 1 | 2026-05-01 | Initial |

## Notes

- **Kotlin Build Issue**: Removed separate Kotlin Gradle Plugin to use built-in Kotlin support
- **NDK License**: Android NDK licenses require manual acceptance via SDK Manager
- **Thermal Printer**: ESC/POS raw commands not exposed in gcprinter v1.0.7 (top margin requires hardware settings)
