-- Loyalty Program V2 (Multi-program, offers, redemptions, notifications)
-- Safe migration for existing installations.

CREATE TABLE IF NOT EXISTS loyalty_programs (
  id INT NOT NULL AUTO_INCREMENT,
  shop_id INT NOT NULL,
  program_name VARCHAR(120) NOT NULL,
  description TEXT NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  earn_spend_amount DECIMAL(10,2) NOT NULL DEFAULT 20.00,
  earn_points INT NOT NULL DEFAULT 1,
  redeem_points_required INT NOT NULL DEFAULT 100,
  redeem_value DECIMAL(10,2) NOT NULL DEFAULT 50.00,
  minimum_redeem_points INT NOT NULL DEFAULT 100,
  expiry_months INT NOT NULL DEFAULT 6,
  birthday_reward_type ENUM('NONE', 'FREE_DESSERT', 'COUPON', 'CUSTOM') NOT NULL DEFAULT 'FREE_DESSERT',
  birthday_reward_value VARCHAR(255) NULL,
  created_by VARCHAR(120) NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_loyalty_programs_shop (shop_id),
  KEY idx_loyalty_programs_active (shop_id, is_active)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS loyalty_member_programs (
  id INT NOT NULL AUTO_INCREMENT,
  shop_id INT NOT NULL,
  program_id INT NOT NULL,
  member_id INT NOT NULL,
  points_balance INT NOT NULL DEFAULT 0,
  lifetime_points INT NOT NULL DEFAULT 0,
  status ENUM('active', 'inactive') NOT NULL DEFAULT 'active',
  enrolled_on TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  last_activity_at TIMESTAMP NULL DEFAULT NULL,
  expires_at DATETIME NULL DEFAULT NULL,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uniq_loyalty_member_program (shop_id, program_id, member_id),
  KEY idx_loyalty_member_program_shop (shop_id),
  KEY idx_loyalty_member_program_program (program_id),
  KEY idx_loyalty_member_program_member (member_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

SET @program_id_col_type := (
  SELECT COLUMN_TYPE
  FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 'loyalty_programs'
    AND COLUMN_NAME = 'id'
  LIMIT 1
);

SET @ddl := IF(
  @program_id_col_type IS NULL,
  'SELECT 1',
  CONCAT('ALTER TABLE loyalty_member_programs MODIFY COLUMN program_id ', @program_id_col_type, ' NOT NULL')
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @member_id_col_type := (
  SELECT COLUMN_TYPE
  FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 'loyalty_members'
    AND COLUMN_NAME = 'id'
  LIMIT 1
);

SET @ddl := IF(
  @member_id_col_type IS NULL,
  'SELECT 1',
  CONCAT('ALTER TABLE loyalty_member_programs MODIFY COLUMN member_id ', @member_id_col_type, ' NOT NULL')
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @ddl := (
  SELECT IF(
    NOT EXISTS (
      SELECT 1
      FROM information_schema.TABLES
      WHERE TABLE_SCHEMA = DATABASE()
        AND TABLE_NAME = 'loyalty_programs'
    ),
    'SELECT 1',
    IF(
      EXISTS (
        SELECT 1
        FROM information_schema.REFERENTIAL_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA = DATABASE()
          AND TABLE_NAME = 'loyalty_member_programs'
          AND CONSTRAINT_NAME = 'fk_loyalty_member_program_program'
      ),
      'SELECT 1',
      'ALTER TABLE loyalty_member_programs ADD CONSTRAINT fk_loyalty_member_program_program FOREIGN KEY (program_id) REFERENCES loyalty_programs(id) ON DELETE CASCADE'
    )
  )
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @ddl := (
  SELECT IF(
    NOT EXISTS (
      SELECT 1
      FROM information_schema.TABLES
      WHERE TABLE_SCHEMA = DATABASE()
        AND TABLE_NAME = 'loyalty_members'
    ),
    'SELECT 1',
    IF(
      EXISTS (
        SELECT 1
        FROM information_schema.REFERENTIAL_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA = DATABASE()
          AND TABLE_NAME = 'loyalty_member_programs'
          AND CONSTRAINT_NAME = 'fk_loyalty_member_program_member'
      ),
      'SELECT 1',
      'ALTER TABLE loyalty_member_programs ADD CONSTRAINT fk_loyalty_member_program_member FOREIGN KEY (member_id) REFERENCES loyalty_members(id) ON DELETE CASCADE'
    )
  )
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

CREATE TABLE IF NOT EXISTS loyalty_offers (
  id INT NOT NULL AUTO_INCREMENT,
  shop_id INT NOT NULL,
  program_id INT NOT NULL, 
  offer_name VARCHAR(150) NOT NULL,
  offer_type ENUM('DISCOUNT_AMOUNT', 'DISCOUNT_PERCENT', 'FREE_ITEM') NOT NULL,
  points_required INT NOT NULL,
  discount_amount DECIMAL(10,2) NULL,
  discount_percent DECIMAL(8,2) NULL,
  free_item_id INT NULL,
  free_item_name VARCHAR(120) NULL,
  min_bill_amount DECIMAL(10,2) NOT NULL DEFAULT 0,
  max_discount_amount DECIMAL(10,2) NULL,
  offer_description TEXT NULL,
  is_active TINYINT(1) NOT NULL DEFAULT 1,
  start_at DATETIME NULL,
  end_at DATETIME NULL,
  created_by VARCHAR(120) NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_loyalty_offers_shop (shop_id),
  KEY idx_loyalty_offers_program (program_id),
  KEY idx_loyalty_offers_active (is_active),
  CONSTRAINT fk_loyalty_offers_program FOREIGN KEY (program_id) REFERENCES loyalty_programs(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE IF NOT EXISTS loyalty_redemptions (
  id INT NOT NULL AUTO_INCREMENT,
  shop_id INT NOT NULL,
  program_id INT NOT NULL,
  member_program_id INT NOT NULL,
  member_id INT NOT NULL,
  customer_id INT NOT NULL,
  bill_id INT NULL,
  offer_id INT NULL,
  offer_name VARCHAR(150) NULL,
  offer_type VARCHAR(40) NULL,
  points_used INT NOT NULL,
  discount_value DECIMAL(10,2) NOT NULL DEFAULT 0,
  free_item_name VARCHAR(120) NULL,
  note VARCHAR(255) NULL,
  created_by VARCHAR(120) NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_loyalty_redemptions_shop (shop_id),
  KEY idx_loyalty_redemptions_member (member_id),
  KEY idx_loyalty_redemptions_customer (customer_id),
  KEY idx_loyalty_redemptions_bill (bill_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

SET @red_program_col_type := (
  SELECT COLUMN_TYPE
  FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 'loyalty_programs'
    AND COLUMN_NAME = 'id'
  LIMIT 1
);

SET @ddl := IF(
  @red_program_col_type IS NULL,
  'SELECT 1',
  CONCAT('ALTER TABLE loyalty_redemptions MODIFY COLUMN program_id ', @red_program_col_type, ' NOT NULL')
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @red_member_program_col_type := (
  SELECT COLUMN_TYPE
  FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 'loyalty_member_programs'
    AND COLUMN_NAME = 'id'
  LIMIT 1
);

SET @ddl := IF(
  @red_member_program_col_type IS NULL,
  'SELECT 1',
  CONCAT('ALTER TABLE loyalty_redemptions MODIFY COLUMN member_program_id ', @red_member_program_col_type, ' NOT NULL')
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @red_member_col_type := (
  SELECT COLUMN_TYPE
  FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 'loyalty_members'
    AND COLUMN_NAME = 'id'
  LIMIT 1
);

SET @ddl := IF(
  @red_member_col_type IS NULL,
  'SELECT 1',
  CONCAT('ALTER TABLE loyalty_redemptions MODIFY COLUMN member_id ', @red_member_col_type, ' NOT NULL')
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @red_customer_col_type := (
  SELECT COLUMN_TYPE
  FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 'customers'
    AND COLUMN_NAME = 'id'
  LIMIT 1
);

SET @ddl := IF(
  @red_customer_col_type IS NULL,
  'SELECT 1',
  CONCAT('ALTER TABLE loyalty_redemptions MODIFY COLUMN customer_id ', @red_customer_col_type, ' NOT NULL')
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @red_offer_col_type := (
  SELECT COLUMN_TYPE
  FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 'loyalty_offers'
    AND COLUMN_NAME = 'id'
  LIMIT 1
);

SET @ddl := IF(
  @red_offer_col_type IS NULL,
  'SELECT 1',
  CONCAT('ALTER TABLE loyalty_redemptions MODIFY COLUMN offer_id ', @red_offer_col_type, ' NULL')
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @ddl := (
  SELECT IF(
    NOT EXISTS (
      SELECT 1 FROM information_schema.TABLES
      WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'loyalty_programs'
    ),
    'SELECT 1',
    IF(
      EXISTS (
        SELECT 1 FROM information_schema.REFERENTIAL_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA = DATABASE()
          AND TABLE_NAME = 'loyalty_redemptions'
          AND CONSTRAINT_NAME = 'fk_loyalty_redemptions_program'
      ),
      'SELECT 1',
      'ALTER TABLE loyalty_redemptions ADD CONSTRAINT fk_loyalty_redemptions_program FOREIGN KEY (program_id) REFERENCES loyalty_programs(id) ON DELETE CASCADE'
    )
  )
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @ddl := (
  SELECT IF(
    NOT EXISTS (
      SELECT 1 FROM information_schema.TABLES
      WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'loyalty_member_programs'
    ),
    'SELECT 1',
    IF(
      EXISTS (
        SELECT 1 FROM information_schema.REFERENTIAL_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA = DATABASE()
          AND TABLE_NAME = 'loyalty_redemptions'
          AND CONSTRAINT_NAME = 'fk_loyalty_redemptions_member_program'
      ),
      'SELECT 1',
      'ALTER TABLE loyalty_redemptions ADD CONSTRAINT fk_loyalty_redemptions_member_program FOREIGN KEY (member_program_id) REFERENCES loyalty_member_programs(id) ON DELETE CASCADE'
    )
  )
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @ddl := (
  SELECT IF(
    NOT EXISTS (
      SELECT 1 FROM information_schema.TABLES
      WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'loyalty_members'
    ),
    'SELECT 1',
    IF(
      EXISTS (
        SELECT 1 FROM information_schema.REFERENTIAL_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA = DATABASE()
          AND TABLE_NAME = 'loyalty_redemptions'
          AND CONSTRAINT_NAME = 'fk_loyalty_redemptions_member'
      ),
      'SELECT 1',
      'ALTER TABLE loyalty_redemptions ADD CONSTRAINT fk_loyalty_redemptions_member FOREIGN KEY (member_id) REFERENCES loyalty_members(id) ON DELETE CASCADE'
    )
  )
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @ddl := (
  SELECT IF(
    NOT EXISTS (
      SELECT 1 FROM information_schema.TABLES
      WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'customers'
    ),
    'SELECT 1',
    IF(
      EXISTS (
        SELECT 1 FROM information_schema.REFERENTIAL_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA = DATABASE()
          AND TABLE_NAME = 'loyalty_redemptions'
          AND CONSTRAINT_NAME = 'fk_loyalty_redemptions_customer'
      ),
      'SELECT 1',
      'ALTER TABLE loyalty_redemptions ADD CONSTRAINT fk_loyalty_redemptions_customer FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE CASCADE'
    )
  )
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @ddl := (
  SELECT IF(
    NOT EXISTS (
      SELECT 1 FROM information_schema.TABLES
      WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'loyalty_offers'
    ),
    'SELECT 1',
    IF(
      EXISTS (
        SELECT 1 FROM information_schema.REFERENTIAL_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA = DATABASE()
          AND TABLE_NAME = 'loyalty_redemptions'
          AND CONSTRAINT_NAME = 'fk_loyalty_redemptions_offer'
      ),
      'SELECT 1',
      'ALTER TABLE loyalty_redemptions ADD CONSTRAINT fk_loyalty_redemptions_offer FOREIGN KEY (offer_id) REFERENCES loyalty_offers(id) ON DELETE SET NULL'
    )
  )
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

CREATE TABLE IF NOT EXISTS loyalty_notification_queue (
  id INT NOT NULL AUTO_INCREMENT,
  shop_id INT NOT NULL,
  member_id INT NOT NULL,
  customer_id INT NOT NULL,
  channel ENUM('LINE', 'SMS') NOT NULL DEFAULT 'LINE',
  template_key VARCHAR(100) NOT NULL,
  message TEXT NOT NULL,
  status ENUM('PENDING', 'SENT', 'FAILED') NOT NULL DEFAULT 'PENDING',
  payload_json JSON NULL,
  error_message VARCHAR(255) NULL,
  sent_at DATETIME NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  KEY idx_loyalty_notification_shop (shop_id),
  KEY idx_loyalty_notification_status (status),
  KEY idx_loyalty_notification_customer (customer_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

SET @nq_member_col_type := (
  SELECT COLUMN_TYPE
  FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 'loyalty_members'
    AND COLUMN_NAME = 'id'
  LIMIT 1
);

SET @ddl := IF(
  @nq_member_col_type IS NULL,
  'SELECT 1',
  CONCAT('ALTER TABLE loyalty_notification_queue MODIFY COLUMN member_id ', @nq_member_col_type, ' NOT NULL')
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @nq_customer_col_type := (
  SELECT COLUMN_TYPE
  FROM information_schema.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE()
    AND TABLE_NAME = 'customers'
    AND COLUMN_NAME = 'id'
  LIMIT 1
);

SET @ddl := IF(
  @nq_customer_col_type IS NULL,
  'SELECT 1',
  CONCAT('ALTER TABLE loyalty_notification_queue MODIFY COLUMN customer_id ', @nq_customer_col_type, ' NOT NULL')
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @ddl := (
  SELECT IF(
    NOT EXISTS (
      SELECT 1 FROM information_schema.TABLES
      WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'loyalty_members'
    ),
    'SELECT 1',
    IF(
      EXISTS (
        SELECT 1 FROM information_schema.REFERENTIAL_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA = DATABASE()
          AND TABLE_NAME = 'loyalty_notification_queue'
          AND CONSTRAINT_NAME = 'fk_loyalty_notification_member'
      ),
      'SELECT 1',
      'ALTER TABLE loyalty_notification_queue ADD CONSTRAINT fk_loyalty_notification_member FOREIGN KEY (member_id) REFERENCES loyalty_members(id) ON DELETE CASCADE'
    )
  )
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @ddl := (
  SELECT IF(
    NOT EXISTS (
      SELECT 1 FROM information_schema.TABLES
      WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'customers'
    ),
    'SELECT 1',
    IF(
      EXISTS (
        SELECT 1 FROM information_schema.REFERENTIAL_CONSTRAINTS
        WHERE CONSTRAINT_SCHEMA = DATABASE()
          AND TABLE_NAME = 'loyalty_notification_queue'
          AND CONSTRAINT_NAME = 'fk_loyalty_notification_customer'
      ),
      'SELECT 1',
      'ALTER TABLE loyalty_notification_queue ADD CONSTRAINT fk_loyalty_notification_customer FOREIGN KEY (customer_id) REFERENCES customers(id) ON DELETE CASCADE'
    )
  )
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @ddl := (
  SELECT IF(
    EXISTS (
      SELECT 1
      FROM information_schema.COLUMNS
      WHERE TABLE_SCHEMA = DATABASE()
        AND TABLE_NAME = 'loyalty_transactions'
        AND COLUMN_NAME = 'program_id'
    ),
    'SELECT 1',
    'ALTER TABLE loyalty_transactions ADD COLUMN program_id INT NULL AFTER customer_id'
  )
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @ddl := (
  SELECT IF(
    EXISTS (
      SELECT 1
      FROM information_schema.COLUMNS
      WHERE TABLE_SCHEMA = DATABASE()
        AND TABLE_NAME = 'loyalty_transactions'
        AND COLUMN_NAME = 'member_program_id'
    ),
    'SELECT 1',
    'ALTER TABLE loyalty_transactions ADD COLUMN member_program_id INT NULL AFTER program_id'
  )
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @ddl := (
  SELECT IF(
    EXISTS (
      SELECT 1
      FROM information_schema.COLUMNS
      WHERE TABLE_SCHEMA = DATABASE()
        AND TABLE_NAME = 'loyalty_transactions'
        AND COLUMN_NAME = 'offer_id'
    ),
    'SELECT 1',
    'ALTER TABLE loyalty_transactions ADD COLUMN offer_id INT NULL AFTER bill_id'
  )
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

SET @ddl := (
  SELECT IF(
    EXISTS (
      SELECT 1
      FROM information_schema.COLUMNS
      WHERE TABLE_SCHEMA = DATABASE()
        AND TABLE_NAME = 'loyalty_transactions'
        AND COLUMN_NAME = 'offer_name'
    ),
    'SELECT 1',
    'ALTER TABLE loyalty_transactions ADD COLUMN offer_name VARCHAR(150) NULL AFTER offer_id'
  )
);
PREPARE stmt FROM @ddl;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;
