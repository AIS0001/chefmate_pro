# Stock Inventory System Migration Plan
## NightPulse → ChefMate

**Date:** June 24, 2026  
**Source:** F:\WORK\Development\nightpulse  
**Target:** F:\WORK\Development\chefmatePro2  

---

## Overview

Migrate the following features from NightPulse to ChefMate:

1. ✅ **Linked Stock** - Items can share physical stock with another item
2. ✅ **Bill Cancellation Stock Reversal** - Cancelling a bill reverses its stock deductions
3. ✅ **Reset All Stock to 0** - Button to wipe all stock
4. ✅ **Reset Invoice Numbering** - Admin feature to reset invoice numbers
5. ✅ **Reset Shop Data** - Super admin feature for full transactional wipe
6. ✅ **Android Stock Deduction** - Auto-deduct stock on bill save
7. ✅ **Bill History Invoice Number Fix** - Display inv_number instead of id

---

## Files to Update

### Backend (chefmatePro2.0_backend)

#### Database
- [ ] `database/add_linked_stock_item_id.sql` - **NEW** migration file

#### Services
- [ ] `services/stockService.js`
  - Add `resolveStockProductId()` helper
  - Update `addStock()`, `removeStock()`, `removeStockWithVariants()`
  - Add `reverseStockForReferenceIds()`
  - Update `getStockLevel()`, `getStockReport()`
  - Add `resetAllStock()`

#### Controllers
- [ ] `controllers/stockController.js`
  - Update `getAllStock()` to return `also_listed_as`
  - Add `cancelBillStock()` endpoint
  - Add `resetAllStock()` endpoint
  - Update for stock deduction on Android sales

- [ ] `controllers/billControl.js`
  - Add `resetInvoiceNumbering()` endpoint

- [ ] `controllers/shopResetController.js` - **NEW** file

#### Routes
- [ ] `routes/stockRoutes.js`
  - Add `/cancel-bill/:billId` route
  - Add `/reset-all` route

- [ ] `routes/userRoutes.js`
  - Add `/reset-invoice-numbering` route

- [ ] `routes/superAdminRoutes.js`
  - Add `/super-admin/shops/:shop_id/reset-data` route

#### Controllers
- [ ] `controllers/analyticsController.js`
  - Update for linked stock handling

---

### Frontend (chefmatePro2.0_front)

#### Views/Pages
- [ ] `src/views/reports/billHistory.jsx`
  - Fix invoice number display (inv_number instead of id)
  - Update cancel bill to call `/stock/cancel-bill/:id`

- [ ] `src/views/inventory/newStockAntDesign.jsx`
  - Show "Also sold as:" for linked items
  - Update stock display for linked items

- [ ] `src/views/inventory/stockReportsAnt.jsx`
  - Add "Reset All Stock to 0" button
  - Restrict to manager/admin/super_admin

- [ ] `src/views/pos/newPOSAnt.jsx`
  - Update for stock deductions (if applicable)

- [ ] `src/views/settings/resetInvoiceNumbering.jsx` - **NEW** page
  - Admin-only feature to reset invoice numbering

- [ ] `src/views/superAdmin/ShopsManagement.jsx`
  - Add "Reset Shop Data" button
  - Implement reset modal

#### Modals/Components
- [ ] `src/components/Modals/NewItemModalAnt.jsx`
  - Add "Share Stock With" picker
  - Send `linked_stock_item_id` on create

- [ ] `src/components/Modals/EditItemModalAnt.jsx`
  - Add "Share Stock With" picker
  - Send `linked_stock_item_id` on update

- [ ] `src/components/Modals/CheckBillModalAnt.jsx`
  - Update for stock deduction handling

#### Menu/Navigation
- [ ] `src/components/MenuItems.js`
  - Add "Reset Invoice Numbering" menu item

- [ ] `src/components/Menu_item_vat.js`
  - Update menu structure

#### App Config
- [ ] `src/App.js`
  - Add `/setting/reset-invoice-numbering` route

---

### Android (chefmate_mobile)

#### Services
- [ ] `lib/services/pos_service.dart`
  - Add `deductStockForBill()` method
  - Add `resolveItemByNameAndCategory()` helper

- [ ] `lib/services/reports_service.dart`
  - Update `cancelBill()` to call `/stock/cancel-bill/:id`
  - Remove old generic status update approach

#### Screens
- [ ] `lib/screens/check_bill_screen.dart`
  - Call `PosService.deductStockForBill()` after bill save
  - Add error handling for ambiguous items

- [ ] `lib/screens/bill_history_screen.dart`
  - Update cancel bill logic
  - Use new endpoint

- [ ] `lib/screens/item_form_screen.dart`
  - Add "700" to bottle capacity dropdown
  - Add "Share Stock With" picker
  - Wire into create/update payloads

---

## Implementation Order

1. **Database Migration** - Add `linked_stock_item_id` column
2. **Backend Services** - Update stock service with linked stock logic
3. **Backend Controllers & Routes** - Add new endpoints
4. **Android** - Update stock deduction and bill cancellation
5. **Frontend** - Update UI components and views
6. **Testing** - Verify all features work end-to-end

---

## Key Changes Summary

### Linked Stock Feature
- Items can mark another item as their stock master
- All stock operations transparently redirect to the master
- Only physical quantity redirection (price/category stays separate)
- Single-hop only (no chains)

### Bill Cancellation Stock Reversal
- Cancelling a bill now calls `/stock/cancel-bill/:billId`
- Endpoint resolves order IDs and reverses stock transactions
- Includes fix for order_id collision across cashiers

### Stock Deduction (Android)
- Android now deducts stock on bill save
- Added `deductStockForBill()` to handle stock removal
- Resolves items by name + category from order_items
- Skips ambiguous items with error toast

### Reset Features
- **Reset All Stock** - Wipe all quantities (manager+)
- **Reset Invoice Numbering** - Create new prefix (admin+)
- **Reset Shop Data** - Full transactional wipe (super admin only)

---

## Testing Checklist

- [ ] Linked stock add/remove works
- [ ] Linked stock shows correct balance in both listings
- [ ] Bill cancellation reverses stock
- [ ] Android stock deduction works
- [ ] Reset all stock zeros out all items
- [ ] Reset invoice numbering works
- [ ] Reset shop data cleans transaction history
- [ ] Cross-platform consistency (web, Android, backend)

---

## Risks & Mitigations

| Risk | Mitigation |
|------|-----------|
| Order ID collisions when reversing stock | Filter by `shop_id` + `created_at` window |
| Losing historical stock data on reset | Download backup JSON before reset |
| Ambiguous item resolution (Android) | Skip ambiguous items, show toast, manual update |
| Linked stock chains | Enforce single-hop only in validation |

---

## Status

**Phase:** Planning  
**ETA:** 2-3 hours for full implementation  
**Priority:** High (stock management is critical)

Generated: June 24, 2026
