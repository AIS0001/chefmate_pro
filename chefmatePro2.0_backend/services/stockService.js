/**
 * Stock Management Service
 * Handles all stock operations with unit conversions and smart deduction
 */

const { db } = require('../config/dbconnection');

class StockService {
  /**
   * Resolve the item id whose stock_balance/stock_transactions rows actually
   * hold the physical quantity for `productId`. Returns `productId` itself
   * unless `items.linked_stock_item_id` points elsewhere (a single hop -
   * linked items should not themselves be linked to another linked item).
   */
  async resolveStockProductId(productId) {
    try {
      const [rows] = await db.query('SELECT linked_stock_item_id FROM items WHERE id = ?', [productId]);
      return rows[0]?.linked_stock_item_id || productId;
    } catch (error) {
      return productId;
    }
  }

  /**
   * Auto-populate stock conversions for a product
   * Calculates conversion factors between all units of a product
   * @param {number} productId - Product ID
   */
  async populateStockConversions(productId) {
    try {
      const connection = await db.getConnection();

      try {
        // Get all units for this product
        const [units] = await connection.query(
          'SELECT id, conversion_factor FROM product_units WHERE product_id = ? ORDER BY conversion_factor DESC',
          [productId]
        );

        if (units.length < 2) return; // Need at least 2 units for conversions

        // Create conversions between all pairs of units
        for (let i = 0; i < units.length; i++) {
          for (let j = 0; j < units.length; j++) {
            if (i === j) continue;

            const fromUnit = units[i];
            const toUnit = units[j];
            
            // Conversion factor = fromUnit.conversion_factor / toUnit.conversion_factor
            const conversionFactor = (fromUnit.conversion_factor / toUnit.conversion_factor).toFixed(4);

            // Insert or update conversion
            await connection.query(
              `INSERT INTO stock_conversions (product_id, from_unit_id, to_unit_id, conversion_factor, is_active)
               VALUES (?, ?, ?, ?, 1)
               ON DUPLICATE KEY UPDATE 
                 conversion_factor = VALUES(conversion_factor),
                 is_active = 1`,
              [productId, fromUnit.id, toUnit.id, conversionFactor]
            );
          }
        }

        connection.release();
      } catch (error) {
        connection.release();
        throw error;
      }
    } catch (error) {
      console.error('Error populating stock conversions:', error.message);
      // Don't throw - conversions are optional
    }
  }

  /**
   * Add stock to inventory
   * @param {number} productId - Product/Item ID
   * @param {number} unitId - Unit ID to add
   * @param {number} quantity - Quantity to add
   * @param {number} userId - User adding stock
   * @param {string} referenceType - Type of reference (PURCHASE, ADJUSTMENT, etc.)
   * @param {number} referenceId - ID from reference table
   * @param {string} notes - Additional notes
   */
  async addStock(productId, unitId, quantity, userId, referenceType = 'MANUAL', referenceId = null, notes = '', shopId = null) {
    try {
      const connection = await db.getConnection();
      
      // Start transaction
      await connection.beginTransaction();

      try {
        // Validate product and unit exist
        const [productCheck] = await connection.query(
          'SELECT id, linked_stock_item_id FROM items WHERE id = ?',
          [productId]
        );

        if (productCheck.length === 0) {
          throw new Error('Product not found');
        }

        const linkedMasterId = productCheck[0].linked_stock_item_id || null;

        const [unitCheck] = await connection.query(
          'SELECT id, unit_name, ml_capacity, conversion_factor, is_base_unit FROM product_units WHERE id = ? AND product_id = ?',
          [unitId, productId]
        );

        if (unitCheck.length === 0) {
          throw new Error('Unit not found for this product');
        }

        // Resolve base unit for ML conversion when ml_capacity is missing.
        // For a linked item the physical pool lives under the master item,
        // so the base unit (and the stock_balance/stock_transactions rows
        // below) must be looked up there instead of under productId.
        const [baseUnitRows] = await connection.query(
          'SELECT id, ml_capacity FROM product_units WHERE product_id = ? AND is_base_unit = 1 AND ml_capacity IS NOT NULL LIMIT 1',
          [linkedMasterId || productId]
        );

        const baseUnit = baseUnitRows[0] || null;
        const unitMlCapacity = unitCheck[0].ml_capacity ?? (baseUnit?.ml_capacity && unitCheck[0].conversion_factor
          ? baseUnit.ml_capacity * unitCheck[0].conversion_factor
          : null);
        const totalMlAdded = unitMlCapacity ? quantity * unitMlCapacity : null;

        // Where to actually credit the physical stock: the item's own
        // (productId, unitId) normally, or the linked master's base unit
        // when this item shares its stock with another item.
        let stockProductId = productId;
        let stockUnitId = unitId;
        let stockQuantity = quantity;
        let stockNotes = notes;

        if (linkedMasterId) {
          if (!baseUnit) {
            throw new Error('Linked stock item has no base unit configured');
          }
          stockProductId = linkedMasterId;
          stockUnitId = baseUnit.id;
          stockQuantity = totalMlAdded ? totalMlAdded / baseUnit.ml_capacity : quantity;
          stockNotes = `${notes} (added via linked item #${productId})`.trim();
        }

        // Record transaction
        await connection.query(
          `INSERT INTO stock_transactions
           (product_id, transaction_type, unit_id, quantity, reference_type, reference_id, user_id, notes, quantity_in_ml, shop_id)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          [
            stockProductId,
            'ADD',
            stockUnitId,
            stockQuantity,
            referenceType,
            referenceId,
            userId,
            stockNotes,
            totalMlAdded,
            shopId
          ]
        );

        // Update or create stock balance for the added unit
        const [existingBalance] = await connection.query(
          'SELECT id, current_quantity FROM stock_balance WHERE product_id = ? AND unit_id = ?',
          [stockProductId, stockUnitId]
        );

        if (existingBalance.length > 0) {
          await connection.query(
            'UPDATE stock_balance SET current_quantity = current_quantity + ? WHERE product_id = ? AND unit_id = ?',
            [stockQuantity, stockProductId, stockUnitId]
          );
        } else {
          await connection.query(
            'INSERT INTO stock_balance (product_id, unit_id, current_quantity) VALUES (?, ?, ?)',
            [stockProductId, stockUnitId, stockQuantity]
          );
        }

        // Auto-update all other units based on ML conversion (for liquor products)
        if (totalMlAdded) {
          // Get all other units for the product that actually owns the pool
          const [allUnits] = await connection.query(
            'SELECT id, unit_name, ml_capacity, conversion_factor, is_base_unit FROM product_units WHERE product_id = ? AND id != ?',
            [stockProductId, stockUnitId]
          );

          // Update stock balance for each unit based on ML capacity
          for (const unit of allUnits) {
            const unitMl = unit.ml_capacity ?? (baseUnit?.ml_capacity && unit.conversion_factor
              ? baseUnit.ml_capacity * unit.conversion_factor
              : null);

            if (!unitMl) {
              continue;
            }

            const quantityInThisUnit = Math.floor(totalMlAdded / unitMl);

            if (quantityInThisUnit > 0) {
              const [unitBalance] = await connection.query(
                'SELECT id FROM stock_balance WHERE product_id = ? AND unit_id = ?',
                [stockProductId, unit.id]
              );

              if (unitBalance.length > 0) {
                await connection.query(
                  'UPDATE stock_balance SET current_quantity = current_quantity + ? WHERE product_id = ? AND unit_id = ?',
                  [quantityInThisUnit, stockProductId, unit.id]
                );
              } else {
                await connection.query(
                  'INSERT INTO stock_balance (product_id, unit_id, current_quantity) VALUES (?, ?, ?)',
                  [stockProductId, unit.id, quantityInThisUnit]
                );
              }
            }
          }
        }

        await connection.commit();
        connection.release();

        // Populate stock conversions for this product (after transaction completes)
        await this.populateStockConversions(productId);

        return {
          success: true,
          message: 'Stock added successfully',
          productId,
          unitId,
          quantity,
          timestamp: new Date()
        };

      } catch (error) {
        await connection.rollback();
        throw error;
      } finally {
        connection.release();
      }

    } catch (error) {
      throw new Error(`Failed to add stock: ${error.message}`);
    }
  }

  /**
   * Remove stock from inventory (for sales, waste, etc.)
   * Intelligently removes from base units when serving units are requested
   * For liquor: If customer orders 30ml peg, it deducts from full bottle stock
   */
  async removeStock(productId, unitId, quantity, userId, referenceType = 'SALE', referenceId = null, notes = '', shopId = null) {
    try {
      const connection = await db.getConnection();
      
      await connection.beginTransaction();

      try {
        const [productCheck] = await connection.query(
          'SELECT id, linked_stock_item_id FROM items WHERE id = ?',
          [productId]
        );
        const linkedMasterId = productCheck[0]?.linked_stock_item_id || null;

        // Get unit details for ML calculation
        const [unitCheck] = await connection.query(
          'SELECT id, unit_name, ml_capacity, conversion_factor, is_base_unit FROM product_units WHERE id = ? AND product_id = ?',
          [unitId, productId]
        );

        if (unitCheck.length === 0) {
          throw new Error('Unit not found for this product');
        }

        const requestedUnit = unitCheck[0];

        // Get base unit for the product that actually owns the physical
        // pool (the linked master, if this item shares its stock)
        const [baseUnitRows] = await connection.query(
          'SELECT id, ml_capacity FROM product_units WHERE product_id = ? AND is_base_unit = 1 AND ml_capacity IS NOT NULL LIMIT 1',
          [linkedMasterId || productId]
        );

        const baseUnit = baseUnitRows[0] || null;

        // Calculate ML capacity of requested unit
        const unitMlCapacity = requestedUnit.ml_capacity ?? (baseUnit?.ml_capacity && requestedUnit.conversion_factor
          ? baseUnit.ml_capacity * requestedUnit.conversion_factor
          : null);
        const quantityInMl = unitMlCapacity ? quantity * unitMlCapacity : null;

        // Determine which (product, unit) to deduct from
        let stockProductId = productId;
        let deductFromUnitId = unitId;
        let quantityToDeduct = quantity;
        let actualQuantityInMl = quantityInMl;

        if (linkedMasterId) {
          if (!baseUnit) {
            throw new Error('Linked stock item has no base unit configured');
          }
          // Shared pool always lives on the master's base unit. Simple
          // (non-ML) units count 1-for-1; ML-based units convert through
          // the master bottle's capacity.
          stockProductId = linkedMasterId;
          deductFromUnitId = baseUnit.id;
          quantityToDeduct = quantityInMl ? quantityInMl / baseUnit.ml_capacity : quantity;
        } else if (!requestedUnit.is_base_unit && baseUnit && quantityInMl) {
          // If requested unit is NOT the base unit and has ML capacity, deduct from base unit instead
          deductFromUnitId = baseUnit.id;
          // Convert ML quantity to proportional base unit quantity.
          // Example: 2 x 30ml from 750ml bottle = 0.08 bottle deduction.
          quantityToDeduct = quantityInMl / baseUnit.ml_capacity;
          actualQuantityInMl = quantityInMl;
        }

        // Check if stock is available in the unit we're deducting from
        const [balance] = await connection.query(
          'SELECT available_quantity, current_quantity FROM stock_balance WHERE product_id = ? AND unit_id = ?',
          [stockProductId, deductFromUnitId]
        );

        if (balance.length === 0) {
          throw new Error(`No stock available for ${requestedUnit.unit_name}. Base unit (${baseUnit?.unit_name || 'bottle'}) required.`);
        }

        if (balance[0].available_quantity < quantityToDeduct) {
          throw new Error(`Insufficient stock. Available: ${balance[0].available_quantity}, Required: ${quantityToDeduct} ${baseUnit?.unit_name || 'units'}`);
        }

        // Record the transaction against whichever (product, unit, quantity)
        // actually gets deducted below - NOT the raw requested unit/quantity,
        // which would desync the audit trail from the real stock_balance
        // change and corrupt any later reversal (e.g. bill cancellation)
        // that replays this row to restore stock.
        await connection.query(
          `INSERT INTO stock_transactions
           (product_id, transaction_type, unit_id, quantity, reference_type, reference_id, user_id, notes, quantity_in_ml, shop_id)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          [
            stockProductId,
            'REMOVE',
            deductFromUnitId,
            quantityToDeduct,
            referenceType,
            referenceId,
            userId,
            linkedMasterId ? `${notes} (sold via linked item #${productId})`.trim() : notes,
            actualQuantityInMl,
            shopId
          ]
        );

        // Deduct from the appropriate unit (base unit for serving units, or the requested unit itself)
        await connection.query(
          'UPDATE stock_balance SET current_quantity = current_quantity - ? WHERE product_id = ? AND unit_id = ?',
          [quantityToDeduct, stockProductId, deductFromUnitId]
        );

        await connection.commit();

        return {
          success: true,
          message: 'Stock removed successfully',
          productId,
          unitId,
          quantity,
          deductedFromUnit: deductFromUnitId,
          deductedQuantity: quantityToDeduct,
          deductedInMl: actualQuantityInMl,
          timestamp: new Date()
        };

      } catch (error) {
        await connection.rollback();
        throw error;
      } finally {
        connection.release();
      }

    } catch (error) {
      throw new Error(`Failed to remove stock: ${error.message}`);
    }
  }

  /**
   * Get current stock level for a product
   */
  async getStockLevel(productId, unitId = null) {
    try {
      // Linked items have no stock_balance rows of their own - the real
      // quantity lives under the master item they share stock with.
      const resolvedProductId = await this.resolveStockProductId(productId);

      let query = `
        SELECT
          sb.id,
          sb.product_id,
          sb.unit_id,
          pu.unit_name,
          pu.ml_capacity,
          sb.current_quantity,
          sb.reserved_quantity,
          sb.available_quantity,
          i.iname as product_name
        FROM stock_balance sb
        JOIN product_units pu ON sb.unit_id = pu.id
        JOIN items i ON sb.product_id = i.id
        WHERE sb.product_id = ?
      `;

      const params = [resolvedProductId];

      if (unitId) {
        query += ' AND sb.unit_id = ?';
        params.push(unitId);
      }

      query += ' ORDER BY pu.is_base_unit DESC, pu.ml_capacity DESC';

      const [results] = await db.query(query, params);
      return results;

    } catch (error) {
      throw new Error(`Failed to get stock level: ${error.message}`);
    }
  }

  /**
   * Get unit conversions for a product
   * Returns all possible conversions and their factors
   */
  async getUnitConversions(productId) {
    try {
      const [results] = await db.query(
        `SELECT 
          sc.id,
          sc.product_id,
          pu1.unit_name as from_unit,
          pu2.unit_name as to_unit,
          pu1.id as from_unit_id,
          pu2.id as to_unit_id,
          sc.conversion_factor,
          pu1.ml_capacity as from_ml_capacity,
          pu2.ml_capacity as to_ml_capacity
        FROM stock_conversions sc
        JOIN product_units pu1 ON sc.from_unit_id = pu1.id
        JOIN product_units pu2 ON sc.to_unit_id = pu2.id
        WHERE sc.product_id = ? AND sc.is_active = 1
        ORDER BY pu1.ml_capacity DESC, pu2.ml_capacity DESC`,
        [productId]
      );

      return results;

    } catch (error) {
      throw new Error(`Failed to get conversions: ${error.message}`);
    }
  }

  /**
   * Convert quantity from one unit to another
   * Smart conversion with ML capacity consideration for liquor
   */
  async convertUnits(productId, fromUnitId, toUnitId, quantity) {
    try {
      // Get unit details
      const [units] = await db.query(
        `SELECT id, unit_name, ml_capacity 
         FROM product_units 
         WHERE id IN (?, ?) AND product_id = ?`,
        [fromUnitId, toUnitId, productId]
      );

      if (units.length < 2) {
        throw new Error('One or both units not found for this product');
      }

      const fromUnit = units.find(u => u.id === fromUnitId);
      const toUnit = units.find(u => u.id === toUnitId);

      if (!fromUnit || !toUnit) {
        throw new Error('Invalid units');
      }

      // Get conversion factor
      const [conversion] = await db.query(
        `SELECT conversion_factor 
         FROM stock_conversions 
         WHERE product_id = ? AND from_unit_id = ? AND to_unit_id = ? AND is_active = 1`,
        [productId, fromUnitId, toUnitId]
      );

      if (conversion.length === 0) {
        throw new Error('No conversion rule found between these units');
      }

      const convertedQuantity = quantity * conversion[0].conversion_factor;

      return {
        success: true,
        from: {
          unitId: fromUnitId,
          unitName: fromUnit.unit_name,
          quantity: quantity,
          mlCapacity: fromUnit.ml_capacity
        },
        to: {
          unitId: toUnitId,
          unitName: toUnit.unit_name,
          quantity: convertedQuantity,
          mlCapacity: toUnit.ml_capacity
        },
        conversionFactor: conversion[0].conversion_factor
      };

    } catch (error) {
      throw new Error(`Unit conversion failed: ${error.message}`);
    }
  }

  /**
   * Smart removal for liquor - can sell in different serving sizes
   * E.g., Remove from 1 bottle when selling 30ML peg
   */
  async removeStockWithVariants(productId, variantId, quantity, userId, referenceId = null, notes = '', shopId = null) {
    try {
      const connection = await db.getConnection();
      
      await connection.beginTransaction();

      try {
        const [productCheck] = await connection.query(
          'SELECT linked_stock_item_id FROM items WHERE id = ?',
          [productId]
        );
        const linkedMasterId = productCheck[0]?.linked_stock_item_id || null;

        // Get variant details (variant pricing/config always belongs to the
        // item that was actually sold, not the linked master)
        const [variant] = await connection.query(
          `SELECT
            pv.id,
            pv.product_id,
            pv.variant_name,
            pv.base_unit_id,
            pv.quantity_in_base_unit,
            pv.ml_quantity,
            pu.ml_capacity
          FROM product_variants pv
          JOIN product_units pu ON pv.base_unit_id = pu.id
          WHERE pv.id = ? AND pv.product_id = ?`,
          [variantId, productId]
        );

        if (variant.length === 0) {
          throw new Error('Variant not found');
        }

        const variantDetail = variant[0];
        const mlSold = variantDetail.ml_quantity ? quantity * variantDetail.ml_quantity : null;

        // Where to deduct the physical quantity from: the item's own base
        // unit normally, or the linked master's base unit when shared.
        let stockProductId = productId;
        let stockUnitId = variantDetail.base_unit_id;
        let baseUnitQuantityNeeded = quantity * variantDetail.quantity_in_base_unit;

        if (linkedMasterId) {
          const [masterBaseRows] = await connection.query(
            'SELECT id, ml_capacity FROM product_units WHERE product_id = ? AND is_base_unit = 1 LIMIT 1',
            [linkedMasterId]
          );
          if (masterBaseRows.length === 0) {
            throw new Error('Linked stock item has no base unit configured');
          }
          stockProductId = linkedMasterId;
          stockUnitId = masterBaseRows[0].id;
          baseUnitQuantityNeeded = mlSold
            ? mlSold / masterBaseRows[0].ml_capacity
            : quantity * variantDetail.quantity_in_base_unit;
        }

        // Check if enough base unit stock
        const [balance] = await connection.query(
          'SELECT available_quantity FROM stock_balance WHERE product_id = ? AND unit_id = ?',
          [stockProductId, stockUnitId]
        );

        if (balance.length === 0 || balance[0].available_quantity < baseUnitQuantityNeeded) {
          throw new Error(
            `Insufficient base unit stock. Available: ${balance[0]?.available_quantity || 0}, Required: ${baseUnitQuantityNeeded}`
          );
        }

        // Record transaction for the variant
        await connection.query(
          `INSERT INTO stock_transactions
           (product_id, transaction_type, unit_id, quantity, quantity_in_ml, reference_type, reference_id, user_id, notes, shop_id)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
          [
            stockProductId,
            'REMOVE',
            stockUnitId,
            baseUnitQuantityNeeded,
            mlSold,
            'SALE',
            referenceId,
            userId,
            linkedMasterId
              ? `Sold as ${quantity}x ${variantDetail.variant_name} via linked item #${productId}. ${notes}`
              : `Sold as ${quantity}x ${variantDetail.variant_name}. ${notes}`,
            shopId
          ]
        );

        // Deduct from stock balance
        await connection.query(
          'UPDATE stock_balance SET current_quantity = current_quantity - ? WHERE product_id = ? AND unit_id = ?',
          [baseUnitQuantityNeeded, stockProductId, stockUnitId]
        );

        await connection.commit();

        return {
          success: true,
          message: 'Stock removed successfully',
          productId,
          variantId,
          variantName: variantDetail.variant_name,
          quantitySold: quantity,
          baseUnitQuantityRemoved: baseUnitQuantityNeeded,
          mlRemoved: variantDetail.ml_quantity ? quantity * variantDetail.ml_quantity : null,
          timestamp: new Date()
        };

      } catch (error) {
        await connection.rollback();
        throw error;
      } finally {
        connection.release();
      }

    } catch (error) {
      throw new Error(`Failed to remove stock with variant: ${error.message}`);
    }
  }

  /**
   * Get all variants for a product
   */
  async getProductVariants(productId) {
    try {
      const [variants] = await db.query(
        `SELECT 
          pv.id,
          pv.product_id,
          pv.variant_name,
          pv.base_unit_id,
          pv.quantity_in_base_unit,
          pv.ml_quantity,
          pv.selling_price,
          pv.cost_price,
          pv.is_active,
          pu.unit_name as base_unit_name,
          pu.ml_capacity as base_unit_ml_capacity
        FROM product_variants pv
        JOIN product_units pu ON pv.base_unit_id = pu.id
        WHERE pv.product_id = ? AND pv.is_active = 1
        ORDER BY pv.ml_quantity ASC`,
        [productId]
      );

      return variants;

    } catch (error) {
      throw new Error(`Failed to get variants: ${error.message}`);
    }
  }

  /**
   * Get complete stock report for a product
   */
  async getStockReport(productId) {
    try {
      // Get product details
      const [product] = await db.query(
        'SELECT id, iname, unit FROM items WHERE id = ?',
        [productId]
      );

      if (product.length === 0) {
        throw new Error('Product not found');
      }

      // Get all units and balances (resolves to the linked master internally)
      const stockLevels = await this.getStockLevel(productId);

      // Get variants
      const variants = await this.getProductVariants(productId);

      // Get recent transactions - these are logged against whichever item
      // actually owns the physical stock pool
      const resolvedProductId = await this.resolveStockProductId(productId);
      const [transactions] = await db.query(
        `SELECT
          st.id,
          st.transaction_type,
          pu.unit_name,
          st.quantity,
          st.quantity_in_ml,
          st.reference_type,
          st.notes,
          st.transaction_date
        FROM stock_transactions st
        JOIN product_units pu ON st.unit_id = pu.id
        WHERE st.product_id = ?
        ORDER BY st.transaction_date DESC
        LIMIT 50`,
        [resolvedProductId]
      );

      return {
        product: product[0],
        currentStock: stockLevels,
        variants: variants,
        recentTransactions: transactions
      };

    } catch (error) {
      throw new Error(`Failed to get stock report: ${error.message}`);
    }
  }

  /**
   * Get low stock alerts
   */
  async getLowStockAlerts() {
    try {
      const [alerts] = await db.query(
        `SELECT
          i.id,
          i.iname as product_name,
          i.min_stock,
          sb.unit_id,
          pu.unit_name,
          sb.current_quantity,
          sb.available_quantity,
          CASE
            WHEN sb.available_quantity <= 0 THEN 'OUT_OF_STOCK'
            WHEN sb.available_quantity < (i.min_stock * 0.5) THEN 'CRITICAL'
            WHEN sb.available_quantity < i.min_stock THEN 'LOW'
          END as alert_level
        FROM stock_balance sb
        JOIN product_units pu ON sb.unit_id = pu.id
        JOIN items i ON sb.product_id = i.id
        WHERE sb.available_quantity < i.min_stock
        ORDER BY sb.available_quantity ASC`
      );

      return alerts;

    } catch (error) {
      throw new Error(`Failed to get low stock alerts: ${error.message}`);
    }
  }

  /**
   * Revert the stock deducted for one or more sale reference ids (the
   * order number the POS passed as `referenceId` to removeStock /
   * removeStockWithVariants at sale time - NOT final_bill.id, which has no
   * stored link to the order. The caller is responsible for resolving a
   * bill to its order id(s), e.g. via order_items.invoice_number).
   * Reverses by replaying the original stock_transactions audit trail, so
   * this works correctly for linked items with no extra logic needed here.
   *
   * IMPORTANT: `reference_id` (the POS order number) is only generated to be
   * unique per cashier - `MAX(order_number) WHERE userid = <cashier>) + 1`.
   * It is NOT unique per shop or globally: two completely unrelated bills
   * (even in the same shop) can share the same order_id if two different
   * cashiers' counters happen to land on the same number (confirmed in
   * production data - bills DM001 and DM002, 28 minutes apart in the same
   * shop, both have order_items.order_id = 2). Matching on reference_id
   * alone can therefore grab and reverse a completely unrelated sale.
   * `shopId` and `createdWindow` (the actual order_items.created_at range
   * for the bill being cancelled, from the caller) narrow the match back
   * down to just this bill's own deduction(s) - stock is always removed in
   * the same request that inserts those order_items rows, so the two
   * timestamps are always seconds apart, never minutes.
   */
  async reverseStockForReferenceIds(referenceIds, userId, shopId = null, createdWindow = null) {
    const ids = (Array.isArray(referenceIds) ? referenceIds : [referenceIds]).filter((id) => id != null);
    if (ids.length === 0) {
      return { success: true, reversedCount: 0 };
    }

    const connection = await db.getConnection();
    await connection.beginTransaction();

    try {
      const WINDOW_BUFFER_MS = 10 * 60 * 1000; // 10 minutes either side
      const conditions = ["reference_type = 'SALE'", 'reference_id IN (?)'];
      const params = [ids];

      if (shopId) {
        conditions.push('shop_id = ?');
        params.push(shopId);
      }

      if (createdWindow?.start && createdWindow?.end) {
        conditions.push('transaction_date BETWEEN ? AND ?');
        params.push(new Date(createdWindow.start.getTime() - WINDOW_BUFFER_MS));
        params.push(new Date(createdWindow.end.getTime() + WINDOW_BUFFER_MS));
      }

      const [transactions] = await connection.query(
        `SELECT id, product_id, unit_id, quantity, quantity_in_ml, reference_id
         FROM stock_transactions
         WHERE ${conditions.join(' AND ')}`,
        params
      );

      for (const txn of transactions) {
        await connection.query(
          `INSERT INTO stock_transactions
           (product_id, transaction_type, unit_id, quantity, quantity_in_ml, reference_type, reference_id, user_id, notes, shop_id)
           VALUES (?, 'ADD', ?, ?, ?, 'CANCEL', ?, ?, ?, ?)`,
          [
            txn.product_id,
            txn.unit_id,
            txn.quantity,
            txn.quantity_in_ml,
            txn.reference_id,
            userId,
            `Reversal of sale transaction #${txn.id} for cancelled order #${txn.reference_id}`,
            shopId
          ]
        );

        await connection.query(
          'UPDATE stock_balance SET current_quantity = current_quantity + ? WHERE product_id = ? AND unit_id = ?',
          [txn.quantity, txn.product_id, txn.unit_id]
        );
      }

      await connection.commit();

      return { success: true, reversedCount: transactions.length };
    } catch (error) {
      await connection.rollback();
      throw new Error(`Failed to reverse stock: ${error.message}`);
    } finally {
      connection.release();
    }
  }

  /**
   * Reset every stock_balance row for a shop back to 0, so the shop can
   * start fresh adding stock quantities. Logs a compensating ADJUST_OUT
   * stock_transactions row (reference_type='RESET_ALL') for every non-zero
   * balance first, so the reset itself stays visible in the audit trail
   * instead of silently erasing history.
   */
  async resetAllStock(shopId, userId) {
    const connection = await db.getConnection();
    await connection.beginTransaction();

    try {
      const [rows] = await connection.query(
        `SELECT sb.id, sb.product_id, sb.unit_id, sb.current_quantity
         FROM stock_balance sb
         JOIN items i ON sb.product_id = i.id
         WHERE i.shop_id = ? AND (sb.current_quantity != 0 OR sb.reserved_quantity != 0)`,
        [shopId]
      );

      for (const row of rows) {
        if (Number(row.current_quantity) !== 0) {
          await connection.query(
            `INSERT INTO stock_transactions
             (product_id, transaction_type, unit_id, quantity, reference_type, user_id, notes, shop_id)
             VALUES (?, 'ADJUST_OUT', ?, ?, 'RESET_ALL', ?, ?, ?)`,
            [row.product_id, row.unit_id, row.current_quantity, userId, 'Bulk stock reset to 0', shopId]
          );
        }
      }

      await connection.query(
        `UPDATE stock_balance sb
         JOIN items i ON sb.product_id = i.id
         SET sb.current_quantity = 0, sb.reserved_quantity = 0
         WHERE i.shop_id = ?`,
        [shopId]
      );

      await connection.commit();

      return { success: true, resetCount: rows.length };
    } catch (error) {
      await connection.rollback();
      throw new Error(`Failed to reset stock: ${error.message}`);
    } finally {
      connection.release();
    }
  }
}

module.exports = new StockService();
