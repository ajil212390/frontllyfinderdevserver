# 📊 Complete Database Architecture & Relational Schema Guide

> **Project**: Multi-Store B2B Supply Chain, Product Catalog & Omnichannel Mobile System  
> **Database Engine**: MySQL 8.x / MariaDB (InnoDB, `utf8mb4_unicode_ci`)  
> **Generated Date**: 2026-09-15  

---

## 📐 1. Entity Relationship Overview (ERD)

```mermaid
erDiagram
    companycategory ||--o{ company : "categorizes"
    company ||--o{ users : "has login"
    company ||--o{ products : "owns catalog"
    company ||--o{ customer : "manages ledger"
    company ||--o{ supplier : "connects to"
    company ||--o{ supplier_order : "places orders"
    company ||--o{ conversation : "participates in"
    
    productcategory ||--o{ products : "classifies"
    productunit ||--o{ products : "measures"
    
    customer ||--o{ customerbill : "has bills/ledgers"
    
    supplieruser ||--o{ supplier_manager : "employs"
    supplier_manager ||--o{ supplier_executive : "supervises"
    supplier_executive ||--o{ executive_allocation : "allocated to"
    company ||--o{ executive_allocation : "visited by"
    
    supplier ||--o{ supplier_product : "supplies"
    products ||--o{ supplier_product : "mapped to"

    productcategory ||--o{ global_product : "classifies"
    productunit ||--o{ global_product : "measures"
    global_product ||--o{ supplier_catalog_product : "shared identity"
    supplieruser ||--o{ supplier_catalog_product : "owns catalog entries"
    company ||--o{ company_supplier_mapping : "connects to suppliers"
    supplieruser ||--o{ company_supplier_mapping : "connected supplier"
    company_supplier_mapping ||--o{ mapping_product : "selects products"
    supplier_catalog_product ||--o{ mapping_product : "selected by companies"
    
    supplier ||--o{ supplier_order : "receives"
    supplier_executive ||--o{ supplier_order : "books order"
    supplier_order ||--o{ supplier_order_item : "contains"
    products ||--o{ supplier_order_item : "item product"
    
    supplier ||--o{ supplierbill : "invoices"
    company ||--o{ supplierbill : "billed to"
    
    enduser ||--o{ conversation : "chats with store"
    supplier_executive ||--o{ conversation : "chats with store"
    conversation ||--o{ chat_message : "contains messages"
```

## Normalized supplier product flow

The normalized catalog uses four managed Django models and their existing
MySQL tables:

| Table | Role |
|---|---|
| `global_product` | Shared product identity, category, unit, and image. |
| `supplier_catalog_product` | Supplier-owned name, availability, and confirmation status for a global product. |
| `company_supplier_mapping` | The active or historical connection between one company and one supplier account. |
| `mapping_product` | A company's active or historical selection of a supplier catalog entry. |

`mapping_product` stores both `MappingId` and `SupplierId`, and both
`SupplierProductId` and `SupplierId`. Composite foreign keys enforce that the
selected catalog product belongs to the supplier on the company-supplier
mapping. Virtual generated `ActiveSlot` columns plus unique constraints allow
only one active connection per company/supplier and one active selection per
connection/catalog-product pair, while retaining inactive history.

The normalized catalog migration is
`products.0019_manage_normalized_product_schema`. Migration
`products.0021_ensure_company_gst_column` also ensures the nullable
`company.companygstnumber` field exists on restored databases.
Apply it with `python manage.py migrate` on MySQL 8.0.16 or newer. It requires
the existing `company`, `supplieruser`, `productcategory`, and `productunit`
tables. Existing normalized tables are checked and reconciled idempotently;
an existing table missing required non-generated columns is reported as a
schema mismatch rather than dropped or recreated. The standalone
`sql_0018_redesign_four_table_architecture.sql` file contains DDL only and does
not copy legacy rows or create staging tables.

The legacy company catalog (`products`) and supplier catalog (`supplier_product`)
are not dropped, truncated, or backfilled by this migration. Treat them as
compatibility tables and possible later cleanup candidates only; any retirement
or data migration requires a separate plan.

---

## 🗄️ 2. Comprehensive Data Dictionary

### 1. `companycategory`
**Purpose**: Lookup categories for retail stores and businesses (e.g. Grocery, Bakery, Supermarket, Stationary).

| Column Name | Data Type | Nullable | Key | Default | Foreign Key Reference / Constraints |
|---|---|---|---|---|---|
| `categoryid` | `int` | **NOT NULL** | **PRI** | - | `auto_increment` |
| `categoryname` | `varchar(30)` | NULL | - | - | - |

```sql
CREATE TABLE IF NOT EXISTS `companycategory` (
  `categoryid` int NOT NULL AUTO_INCREMENT,
  `categoryname` varchar(30) DEFAULT NULL,
  PRIMARY KEY (`categoryid`)
) ENGINE=InnoDB AUTO_INCREMENT=6 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
```

---

### 2. `productcategory`
**Purpose**: Lookup categories for catalog products (e.g. Dairy, Bakery, Beverages, Electronics, Household).

| Column Name | Data Type | Nullable | Key | Default | Foreign Key Reference / Constraints |
|---|---|---|---|---|---|
| `productcategoryid` | `int` | **NOT NULL** | **PRI** | - | `auto_increment` |
| `productcategoryname` | `varchar(100)` | **NOT NULL** | - | - | - |

```sql
CREATE TABLE IF NOT EXISTS `productcategory` (
  `productcategoryid` int NOT NULL AUTO_INCREMENT,
  `productcategoryname` varchar(100) NOT NULL,
  PRIMARY KEY (`productcategoryid`)
) ENGINE=InnoDB AUTO_INCREMENT=15 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
```

---

### 3. `productunit`
**Purpose**: Measurement units for inventory and billing (e.g. Pcs, Kg, Litre, Packet, Box, Gm).

| Column Name | Data Type | Nullable | Key | Default | Foreign Key Reference / Constraints |
|---|---|---|---|---|---|
| `productunitid` | `int` | **NOT NULL** | **PRI** | - | `auto_increment` |
| `productunitname` | `varchar(50)` | **NOT NULL** | - | - | - |

```sql
CREATE TABLE IF NOT EXISTS `productunit` (
  `productunitid` int NOT NULL AUTO_INCREMENT,
  `productunitname` varchar(50) NOT NULL,
  PRIMARY KEY (`productunitid`)
) ENGINE=InnoDB AUTO_INCREMENT=6 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
```

---

### 4. `company`
**Purpose**: Retail store / merchant accounts that hold products, manage suppliers, customers, and orders.

| Column Name | Data Type | Nullable | Key | Default | Foreign Key Reference / Constraints |
|---|---|---|---|---|---|
| `companyid` | `int` | **NOT NULL** | **PRI** | - | `auto_increment` |
| `companyname` | `varchar(200)` | **NOT NULL** | - | - | - |
| `companyphonenumber` | `bigint` | NULL | - | - | - |
| `companylocation` | `varchar(200)` | NULL | - | - | - |
| `companyaddress` | `text` | NULL | - | - | - |
| `companygstnumber` | `varchar(50)` | NULL | - | - | GSTIN used to match supplier Excel bills. |
| `categoryid` | `int` | NULL | **MUL** | - | **FK**: -> `companycategory`(`categoryid`) [ON DELETE SET NULL] |

```sql
CREATE TABLE IF NOT EXISTS `company` (
  `companyid` int NOT NULL AUTO_INCREMENT,
  `companyname` varchar(200) NOT NULL,
  `companyphonenumber` bigint DEFAULT NULL,
  `companylocation` varchar(200) DEFAULT NULL,
  `companyaddress` text,
  `companygstnumber` varchar(50) DEFAULT NULL,
  `categoryid` int DEFAULT NULL,
  PRIMARY KEY (`companyid`),
  KEY `company_categoryid_e6674d50_fk_companycategory_categoryid` (`categoryid`),
  CONSTRAINT `company_categoryid_e6674d50_fk_companycategory_categoryid` FOREIGN KEY (`categoryid`) REFERENCES `companycategory` (`categoryid`),
  CONSTRAINT `company_ibfk_1` FOREIGN KEY (`categoryid`) REFERENCES `companycategory` (`categoryid`) ON DELETE SET NULL
) ENGINE=InnoDB AUTO_INCREMENT=7 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
```

---

### 5. `users`
**Purpose**: Store Manager / Admin login credentials linked directly to a company/store account.

| Column Name | Data Type | Nullable | Key | Default | Foreign Key Reference / Constraints |
|---|---|---|---|---|---|
| `userid` | `int` | **NOT NULL** | **PRI** | - | `auto_increment` |
| `username` | `varchar(120)` | **NOT NULL** | - | - | - |
| `useremail` | `varchar(200)` | NULL | - | - | - |
| `userpassword` | `varchar(120)` | **NOT NULL** | - | - | - |
| `companyid` | `int` | NULL | **MUL** | - | **FK**: -> `company`(`companyid`) [ON DELETE SET NULL] |

```sql
CREATE TABLE IF NOT EXISTS `users` (
  `userid` int NOT NULL AUTO_INCREMENT,
  `username` varchar(120) NOT NULL,
  `useremail` varchar(200) DEFAULT NULL,
  `userpassword` varchar(120) NOT NULL,
  `companyid` int DEFAULT NULL,
  PRIMARY KEY (`userid`),
  KEY `users_companyid_084d37f4_fk_company_companyid` (`companyid`),
  CONSTRAINT `users_companyid_084d37f4_fk_company_companyid` FOREIGN KEY (`companyid`) REFERENCES `company` (`companyid`),
  CONSTRAINT `users_ibfk_1` FOREIGN KEY (`companyid`) REFERENCES `company` (`companyid`) ON DELETE SET NULL
) ENGINE=InnoDB AUTO_INCREMENT=6 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
```

---

### 6. `enduser`
**Purpose**: Retail end-customers (mobile app users) who browse store catalogs, place orders, and chat with stores.

| Column Name | Data Type | Nullable | Key | Default | Foreign Key Reference / Constraints |
|---|---|---|---|---|---|
| `endsuerid` | `int` | **NOT NULL** | **PRI** | - | `auto_increment` |
| `endusername` | `varchar(100)` | **NOT NULL** | - | - | - |
| `enduserpassword` | `varchar(100)` | NULL | - | - | - |
| `enduseremail` | `varchar(100)` | NULL | - | - | - |
| `enduserphone` | `varchar(20)` | NULL | - | - | - |

```sql
CREATE TABLE IF NOT EXISTS `enduser` (
  `endsuerid` int NOT NULL AUTO_INCREMENT,
  `endusername` varchar(100) NOT NULL,
  `enduserpassword` varchar(100) DEFAULT NULL,
  `enduseremail` varchar(100) DEFAULT NULL,
  `enduserphone` varchar(20) DEFAULT NULL,
  PRIMARY KEY (`endsuerid`)
) ENGINE=InnoDB AUTO_INCREMENT=4 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
```

---

### 7. `products`
**Purpose**: Product catalog items belonging to a store with SKU barcode, prices, category, and unit.

| Column Name | Data Type | Nullable | Key | Default | Foreign Key Reference / Constraints |
|---|---|---|---|---|---|
| `productid` | `int` | **NOT NULL** | **PRI** | - | `auto_increment` |
| `productname` | `varchar(150)` | **NOT NULL** | - | - | - |
| `productcategoryid` | `int` | NULL | **MUL** | - | **FK**: -> `productcategory`(`productcategoryid`) [ON DELETE NO ACTION] |
| `productunitid` | `int` | NULL | **MUL** | - | **FK**: -> `productunit`(`productunitid`) [ON DELETE NO ACTION] |
| `productprice` | `decimal(18,2)` | **NOT NULL** | - | - | - |
| `productphotopath` | `text` | NULL | - | - | - |
| `dateadded` | `date` | NULL | - | - | - |
| `userid` | `int` | NULL | **MUL** | - | **FK**: -> `users`(`userid`) [ON DELETE NO ACTION] |
| `companyid` | `int` | NULL | **MUL** | - | **FK**: -> `company`(`companyid`) [ON DELETE SET NULL] |
| `coordinates` | `varchar(255)` | NULL | - | - | - |
| `createdat` | `datetime` | NULL | - | - | - |
| `addtype` | `varchar(50)` | NULL | - | - | - |
| `productqty` | `int` | NULL | - | `0` | - |

```sql
CREATE TABLE IF NOT EXISTS `products` (
  `productid` int NOT NULL AUTO_INCREMENT,
  `productname` varchar(150) NOT NULL,
  `productcategoryid` int DEFAULT NULL,
  `productunitid` int DEFAULT NULL,
  `productprice` decimal(18,2) NOT NULL,
  `productphotopath` text,
  `dateadded` date DEFAULT NULL,
  `userid` int DEFAULT NULL,
  `companyid` int DEFAULT NULL,
  `coordinates` varchar(255) DEFAULT NULL,
  `createdat` datetime DEFAULT NULL,
  `addtype` varchar(50) DEFAULT NULL,
  `productqty` int DEFAULT '0',
  PRIMARY KEY (`productid`),
  KEY `products_productcategoryid_ae3f259a_fk_productca` (`productcategoryid`),
  KEY `products_productunitid_b24fcd9f_fk_productunit_productunitid` (`productunitid`),
  KEY `products_userid_0fd324bf_fk_users_userid` (`userid`),
  KEY `products_companyid_79fd84b4_fk_company_companyid` (`companyid`),
  CONSTRAINT `products_companyid_79fd84b4_fk_company_companyid` FOREIGN KEY (`companyid`) REFERENCES `company` (`companyid`),
  CONSTRAINT `products_ibfk_1` FOREIGN KEY (`productcategoryid`) REFERENCES `productcategory` (`productcategoryid`) ON DELETE SET NULL,
  CONSTRAINT `products_ibfk_2` FOREIGN KEY (`productunitid`) REFERENCES `productunit` (`productunitid`) ON DELETE SET NULL,
  CONSTRAINT `products_ibfk_3` FOREIGN KEY (`userid`) REFERENCES `users` (`userid`) ON DELETE SET NULL,
  CONSTRAINT `products_ibfk_4` FOREIGN KEY (`companyid`) REFERENCES `company` (`companyid`) ON DELETE SET NULL,
  CONSTRAINT `products_productcategoryid_ae3f259a_fk_productca` FOREIGN KEY (`productcategoryid`) REFERENCES `productcategory` (`productcategoryid`),
  CONSTRAINT `products_productunitid_b24fcd9f_fk_productunit_productunitid` FOREIGN KEY (`productunitid`) REFERENCES `productunit` (`productunitid`),
  CONSTRAINT `products_userid_0fd324bf_fk_users_userid` FOREIGN KEY (`userid`) REFERENCES `users` (`userid`)
) ENGINE=InnoDB AUTO_INCREMENT=37 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
```

---

### 8. `customer`
**Purpose**: Customer ledger profiles created by retail stores for tracking sales, credits, and customer balances.

| Column Name | Data Type | Nullable | Key | Default | Foreign Key Reference / Constraints |
|---|---|---|---|---|---|
| `customerid` | `int` | **NOT NULL** | **PRI** | - | `auto_increment` |
| `customername` | `varchar(150)` | **NOT NULL** | - | - | - |
| `customerphonenumber` | `varchar(20)` | NULL | - | - | - |
| `customeraddress` | `varchar(255)` | NULL | - | - | - |
| `customeremail` | `varchar(100)` | NULL | - | - | - |
| `customercurrentbal` | `decimal(18,2)` | NULL | - | `0.00` | - |
| `companyid` | `int` | NULL | **MUL** | - | **FK**: -> `company`(`companyid`) [ON DELETE SET NULL] |
| `customerstate` | `varchar(50)` | NULL | - | - | - |
| `customergst` | `varchar(50)` | NULL | - | - | - |
| `customerpincode` | `varchar(20)` | NULL | - | - | - |
| `customerpanno` | `varchar(50)` | NULL | - | - | - |
| `customeropeningbal` | `decimal(18,2)` | NULL | - | `0.00` | - |

```sql
CREATE TABLE IF NOT EXISTS `customer` (
  `customerid` int NOT NULL AUTO_INCREMENT,
  `customername` varchar(150) NOT NULL,
  `customerphonenumber` varchar(20) DEFAULT NULL,
  `customeraddress` varchar(255) DEFAULT NULL,
  `customeremail` varchar(100) DEFAULT NULL,
  `customercurrentbal` decimal(18,2) DEFAULT '0.00',
  `companyid` int DEFAULT NULL,
  `customerstate` varchar(50) DEFAULT NULL,
  `customergst` varchar(50) DEFAULT NULL,
  `customerpincode` varchar(20) DEFAULT NULL,
  `customerpanno` varchar(50) DEFAULT NULL,
  `customeropeningbal` decimal(18,2) DEFAULT '0.00',
  PRIMARY KEY (`customerid`),
  KEY `customer_companyid_a100ba7a_fk_company_companyid` (`companyid`),
  CONSTRAINT `customer_companyid_a100ba7a_fk_company_companyid` FOREIGN KEY (`companyid`) REFERENCES `company` (`companyid`),
  CONSTRAINT `customer_ibfk_1` FOREIGN KEY (`companyid`) REFERENCES `company` (`companyid`) ON DELETE SET NULL
) ENGINE=InnoDB AUTO_INCREMENT=23 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
```

---

### 9. `supplieruser`
**Purpose**: Onboarded B2B Supplier accounts with GST, phone, address, and login credentials.

| Column Name | Data Type | Nullable | Key | Default | Foreign Key Reference / Constraints |
|---|---|---|---|---|---|
| `supplieruserid` | `int` | **NOT NULL** | **PRI** | - | `auto_increment` |
| `suppliername` | `varchar(200)` | NULL | - | - | - |
| `supplierusername` | `varchar(25)` | NULL | - | - | - |
| `supplieruserphone` | `varchar(20)` | NULL | - | - | - |
| `supplieruseremail` | `varchar(30)` | NULL | - | - | - |
| `supplierusergstnumber` | `varchar(50)` | NULL | - | - | - |
| `supplieruserpassword` | `varchar(20)` | NULL | - | - | - |
| `is_active` | `tinyint(1)` | NULL | - | `1` | - |
| `coordinates` | `varchar(255)` | NULL | - | - | - |
| `supplieruseraddress` | `longtext` | NULL | - | - | - |
| `supplierid` | `int` | NULL | - | - | - |
| `location_coordinates` | `varchar(255)` | NULL | - | - | - |

```sql
CREATE TABLE IF NOT EXISTS `supplieruser` (
  `supplieruserid` int NOT NULL AUTO_INCREMENT,
  `suppliername` varchar(200) DEFAULT NULL,
  `supplierusername` varchar(25) DEFAULT NULL,
  `supplieruserphone` varchar(20) DEFAULT NULL,
  `supplieruseremail` varchar(30) DEFAULT NULL,
  `supplierusergstnumber` varchar(50) DEFAULT NULL,
  `supplieruserpassword` varchar(20) DEFAULT NULL,
  `is_active` tinyint(1) DEFAULT '1',
  `coordinates` varchar(255) DEFAULT NULL,
  `supplieruseraddress` longtext,
  `supplierid` int DEFAULT NULL,
  `location_coordinates` varchar(255) DEFAULT NULL,
  PRIMARY KEY (`supplieruserid`)
) ENGINE=InnoDB AUTO_INCREMENT=9 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
```

---

### 10. `supplier`
**Purpose**: Store-specific supplier connections linking onboarded/local suppliers to retail stores.

| Column Name | Data Type | Nullable | Key | Default | Foreign Key Reference / Constraints |
|---|---|---|---|---|---|
| `supplierid` | `int` | **NOT NULL** | **PRI** | - | `auto_increment` |
| `suppliername` | `varchar(150)` | **NOT NULL** | - | - | - |
| `supplierphonenumber` | `varchar(20)` | NULL | - | - | - |
| `supplieraddress` | `varchar(255)` | NULL | - | - | - |
| `supplieremail` | `varchar(100)` | NULL | - | - | - |
| `suppliercurrentbal` | `decimal(18,2)` | NULL | - | `0.00` | - |
| `companyid` | `int` | NULL | **MUL** | - | **FK**: -> `company`(`companyid`) [ON DELETE SET NULL] |
| `supplierstate` | `varchar(50)` | NULL | - | - | - |
| `supplierpincode` | `varchar(20)` | NULL | - | - | - |
| `isconnected` | `tinyint(1)` | NULL | - | `1` | - |
| `supplieropeningbal` | `decimal(18,2)` | NULL | - | `0.00` | - |
| `location_coordinates` | `varchar(255)` | NULL | - | - | - |
| `suppliergst` | `varchar(50)` | NULL | - | - | - |
| `supplierpanno` | `varchar(50)` | NULL | - | - | - |

```sql
CREATE TABLE IF NOT EXISTS `supplier` (
  `supplierid` int NOT NULL AUTO_INCREMENT,
  `suppliername` varchar(150) NOT NULL,
  `supplierphonenumber` varchar(20) DEFAULT NULL,
  `supplieraddress` varchar(255) DEFAULT NULL,
  `supplieremail` varchar(100) DEFAULT NULL,
  `suppliercurrentbal` decimal(18,2) DEFAULT '0.00',
  `companyid` int DEFAULT NULL,
  `supplierstate` varchar(50) DEFAULT NULL,
  `supplierpincode` varchar(20) DEFAULT NULL,
  `isconnected` tinyint(1) DEFAULT '1',
  `supplieropeningbal` decimal(18,2) DEFAULT '0.00',
  `location_coordinates` varchar(255) DEFAULT NULL,
  `suppliergst` varchar(50) DEFAULT NULL,
  `supplierpanno` varchar(50) DEFAULT NULL,
  PRIMARY KEY (`supplierid`),
  KEY `supplier_companyid_375dc5e9_fk_company_companyid` (`companyid`),
  CONSTRAINT `supplier_companyid_375dc5e9_fk_company_companyid` FOREIGN KEY (`companyid`) REFERENCES `company` (`companyid`),
  CONSTRAINT `supplier_ibfk_1` FOREIGN KEY (`companyid`) REFERENCES `company` (`companyid`) ON DELETE SET NULL
) ENGINE=InnoDB AUTO_INCREMENT=26 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
```

---

### 11. `supplier_manager`
**Purpose**: Field sales managers registered under a supplier to manage sales executives and territories.

| Column Name | Data Type | Nullable | Key | Default | Foreign Key Reference / Constraints |
|---|---|---|---|---|---|
| `manager_id` | `int` | **NOT NULL** | **PRI** | - | `auto_increment` |
| `manager_name` | `varchar(100)` | **NOT NULL** | - | - | - |
| `manager_username` | `varchar(100)` | **NOT NULL** | **UNI** | - | - |
| `manager_password` | `varchar(100)` | **NOT NULL** | - | - | - |
| `manager_phone` | `varchar(20)` | NULL | - | - | - |
| `manager_area` | `varchar(100)` | NULL | - | - | - |
| `created_at` | `datetime(6)` | **NOT NULL** | - | - | - |
| `supplier_user_id` | `int` | **NOT NULL** | **MUL** | - | **FK**: -> `supplieruser`(`supplieruserid`) [ON DELETE NO ACTION] |

```sql
CREATE TABLE IF NOT EXISTS `supplier_manager` (
  `manager_id` int NOT NULL AUTO_INCREMENT,
  `manager_name` varchar(100) COLLATE utf8mb4_unicode_ci NOT NULL,
  `manager_username` varchar(100) COLLATE utf8mb4_unicode_ci NOT NULL,
  `manager_password` varchar(100) COLLATE utf8mb4_unicode_ci NOT NULL,
  `manager_phone` varchar(20) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `manager_area` varchar(100) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `created_at` datetime(6) NOT NULL,
  `supplier_user_id` int NOT NULL,
  PRIMARY KEY (`manager_id`),
  UNIQUE KEY `manager_username` (`manager_username`),
  KEY `supplier_manager_supplier_user_id_7ee85058_fk_supplieru` (`supplier_user_id`),
  CONSTRAINT `supplier_manager_supplier_user_id_7ee85058_fk_supplieru` FOREIGN KEY (`supplier_user_id`) REFERENCES `supplieruser` (`supplieruserid`)
) ENGINE=InnoDB AUTO_INCREMENT=16 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
```

---

### 12. `supplier_executive`
**Purpose**: Field sales executives under a supplier manager who visit allocated stores and take orders.

| Column Name | Data Type | Nullable | Key | Default | Foreign Key Reference / Constraints |
|---|---|---|---|---|---|
| `executiveid` | `int` | **NOT NULL** | **PRI** | - | `auto_increment` |
| `executive_name` | `varchar(100)` | **NOT NULL** | - | - | - |
| `executive_username` | `varchar(100)` | **NOT NULL** | **UNI** | - | - |
| `executive_password` | `varchar(100)` | **NOT NULL** | - | - | - |
| `executive_phone` | `varchar(20)` | NULL | - | - | - |
| `created_at` | `datetime(6)` | **NOT NULL** | - | - | - |
| `manager_id` | `int` | **NOT NULL** | **MUL** | - | **FK**: -> `supplier_manager`(`manager_id`) [ON DELETE NO ACTION] |
| `supplier_user_id` | `int` | NULL | **MUL** | - | **FK**: -> `supplieruser`(`supplieruserid`) [ON DELETE NO ACTION] |

```sql
CREATE TABLE IF NOT EXISTS `supplier_executive` (
  `executiveid` int NOT NULL AUTO_INCREMENT,
  `executive_name` varchar(100) COLLATE utf8mb4_unicode_ci NOT NULL,
  `executive_username` varchar(100) COLLATE utf8mb4_unicode_ci NOT NULL,
  `executive_password` varchar(100) COLLATE utf8mb4_unicode_ci NOT NULL,
  `executive_phone` varchar(20) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `created_at` datetime(6) NOT NULL,
  `manager_id` int NOT NULL,
  `supplier_user_id` int DEFAULT NULL,
  PRIMARY KEY (`executiveid`),
  UNIQUE KEY `executive_username` (`executive_username`),
  KEY `supplier_executive_supplier_user_id_2ef7ac09_fk_supplieru` (`supplier_user_id`),
  KEY `supplier_executive_manager_id_565ac266_fk_supplier_` (`manager_id`),
  CONSTRAINT `supplier_executive_manager_id_565ac266_fk_supplier_` FOREIGN KEY (`manager_id`) REFERENCES `supplier_manager` (`manager_id`),
  CONSTRAINT `supplier_executive_supplier_user_id_2ef7ac09_fk_supplieru` FOREIGN KEY (`supplier_user_id`) REFERENCES `supplieruser` (`supplieruserid`)
) ENGINE=InnoDB AUTO_INCREMENT=17 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
```

---

### 13. `executive_allocation`
**Purpose**: Beat plan allocation mapping field sales executives to specific retail store companies.

| Column Name | Data Type | Nullable | Key | Default | Foreign Key Reference / Constraints |
|---|---|---|---|---|---|
| `allocation_id` | `int` | **NOT NULL** | **PRI** | - | `auto_increment` |
| `allocated_at` | `datetime(6)` | **NOT NULL** | - | - | - |
| `company_id` | `int` | **NOT NULL** | **MUL** | - | **FK**: -> `company`(`companyid`) [ON DELETE NO ACTION] |
| `executive_id` | `int` | **NOT NULL** | **MUL** | - | **FK**: -> `supplier_executive`(`executiveid`) [ON DELETE NO ACTION] |

```sql
CREATE TABLE IF NOT EXISTS `executive_allocation` (
  `allocation_id` int NOT NULL AUTO_INCREMENT,
  `allocated_at` datetime(6) NOT NULL,
  `company_id` int NOT NULL,
  `executive_id` int NOT NULL,
  PRIMARY KEY (`allocation_id`),
  UNIQUE KEY `executive_allocation_executive_id_company_id_9d197ab1_uniq` (`executive_id`,`company_id`),
  KEY `executive_allocation_company_id_bcbf875f_fk_company_companyid` (`company_id`),
  CONSTRAINT `executive_allocation_company_id_bcbf875f_fk_company_companyid` FOREIGN KEY (`company_id`) REFERENCES `company` (`companyid`),
  CONSTRAINT `executive_allocation_executive_id_1420f395_fk_supplier_` FOREIGN KEY (`executive_id`) REFERENCES `supplier_executive` (`executiveid`)
) ENGINE=InnoDB AUTO_INCREMENT=45 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
```

---

### 14. `supplier_product`
**Purpose**: Product catalog & special discounted B2B supply prices offered by suppliers to retail stores.

| Column Name | Data Type | Nullable | Key | Default | Foreign Key Reference / Constraints |
|---|---|---|---|---|---|
| `id` | `int` | **NOT NULL** | **PRI** | - | `auto_increment` |
| `supplier_price` | `decimal(18,2)` | NULL | - | - | - |
| `is_active` | `tinyint(1)` | **NOT NULL** | - | - | - |
| `created_at` | `datetime(6)` | **NOT NULL** | - | - | - |
| `companyid` | `int` | **NOT NULL** | **MUL** | - | **FK**: -> `company`(`companyid`) [ON DELETE NO ACTION] |
| `productid` | `int` | **NOT NULL** | **MUL** | - | **FK**: -> `products`(`productid`) [ON DELETE NO ACTION] |
| `supplierid` | `int` | **NOT NULL** | **MUL** | - | **FK**: -> `supplier`(`supplierid`) [ON DELETE NO ACTION] |

```sql
CREATE TABLE IF NOT EXISTS `supplier_product` (
  `id` int NOT NULL AUTO_INCREMENT,
  `supplier_price` decimal(18,2) DEFAULT NULL,
  `is_active` tinyint(1) NOT NULL,
  `created_at` datetime(6) NOT NULL,
  `companyid` int NOT NULL,
  `productid` int NOT NULL,
  `supplierid` int NOT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `supplier_product_supplierid_productid_a6d05fc5_uniq` (`supplierid`,`productid`),
  KEY `supplier_product_companyid_2ba8ca45_fk_company_companyid` (`companyid`),
  KEY `supplier_product_productid_b28c1316_fk_products_productid` (`productid`),
  CONSTRAINT `supplier_product_companyid_2ba8ca45_fk_company_companyid` FOREIGN KEY (`companyid`) REFERENCES `company` (`companyid`),
  CONSTRAINT `supplier_product_productid_b28c1316_fk_products_productid` FOREIGN KEY (`productid`) REFERENCES `products` (`productid`),
  CONSTRAINT `supplier_product_supplierid_d907bd67_fk_supplier_supplierid` FOREIGN KEY (`supplierid`) REFERENCES `supplier` (`supplierid`)
) ENGINE=InnoDB AUTO_INCREMENT=268 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
```

---

### 15. `supplier_order`
**Purpose**: B2B purchase orders placed by field executives or retail stores to suppliers with GPS coordinates.

| Column Name | Data Type | Nullable | Key | Default | Foreign Key Reference / Constraints |
|---|---|---|---|---|---|
| `order_id` | `int` | **NOT NULL** | **PRI** | - | `auto_increment` |
| `total_amount` | `decimal(18,2)` | **NOT NULL** | - | - | - |
| `status` | `varchar(50)` | **NOT NULL** | - | - | - |
| `gps_latitude` | `decimal(10,7)` | NULL | - | - | - |
| `gps_longitude` | `decimal(10,7)` | NULL | - | - | - |
| `created_at` | `datetime(6)` | **NOT NULL** | - | - | - |
| `companyid` | `int` | **NOT NULL** | **MUL** | - | **FK**: -> `company`(`companyid`) [ON DELETE NO ACTION] |
| `executive_id` | `int` | NULL | **MUL** | - | **FK**: -> `supplier_executive`(`executiveid`) [ON DELETE NO ACTION] |
| `supplierid` | `int` | **NOT NULL** | **MUL** | - | **FK**: -> `supplier`(`supplierid`) [ON DELETE NO ACTION] |

```sql
CREATE TABLE IF NOT EXISTS `supplier_order` (
  `order_id` int NOT NULL AUTO_INCREMENT,
  `total_amount` decimal(18,2) NOT NULL,
  `status` varchar(50) COLLATE utf8mb4_unicode_ci NOT NULL,
  `gps_latitude` decimal(10,7) DEFAULT NULL,
  `gps_longitude` decimal(10,7) DEFAULT NULL,
  `created_at` datetime(6) NOT NULL,
  `companyid` int NOT NULL,
  `executive_id` int DEFAULT NULL,
  `supplierid` int NOT NULL,
  PRIMARY KEY (`order_id`),
  KEY `supplier_order_companyid_9969f82a_fk_company_companyid` (`companyid`),
  KEY `supplier_order_executive_id_36eae282_fk_supplier_` (`executive_id`),
  KEY `supplier_order_supplierid_e3dc9bff_fk_supplier_supplierid` (`supplierid`),
  CONSTRAINT `supplier_order_companyid_9969f82a_fk_company_companyid` FOREIGN KEY (`companyid`) REFERENCES `company` (`companyid`),
  CONSTRAINT `supplier_order_executive_id_36eae282_fk_supplier_` FOREIGN KEY (`executive_id`) REFERENCES `supplier_executive` (`executiveid`),
  CONSTRAINT `supplier_order_supplierid_e3dc9bff_fk_supplier_supplierid` FOREIGN KEY (`supplierid`) REFERENCES `supplier` (`supplierid`)
) ENGINE=InnoDB AUTO_INCREMENT=18 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
```

---

### 16. `supplier_order_item`
**Purpose**: Individual line items with quantities and unit prices within a B2B supplier purchase order.

| Column Name | Data Type | Nullable | Key | Default | Foreign Key Reference / Constraints |
|---|---|---|---|---|---|
| `item_id` | `int` | **NOT NULL** | **PRI** | - | `auto_increment` |
| `quantity` | `int` | **NOT NULL** | - | - | - |
| `price_at_order` | `decimal(18,2)` | **NOT NULL** | - | - | - |
| `order_id` | `int` | **NOT NULL** | **MUL** | - | **FK**: -> `supplier_order`(`order_id`) [ON DELETE NO ACTION] |
| `productid` | `int` | **NOT NULL** | **MUL** | - | **FK**: -> `products`(`productid`) [ON DELETE NO ACTION] |
| `supplierproductid` | `int` | NULL | **MUL** | - | **FK**: -> `supplier_product`(`id`) [ON DELETE NO ACTION] |

```sql
CREATE TABLE IF NOT EXISTS `supplier_order_item` (
  `item_id` int NOT NULL AUTO_INCREMENT,
  `quantity` int NOT NULL,
  `price_at_order` decimal(18,2) NOT NULL,
  `order_id` int NOT NULL,
  `productid` int NOT NULL,
  `supplierproductid` int DEFAULT NULL,
  PRIMARY KEY (`item_id`),
  KEY `supplier_order_item_order_id_7f24fe80_fk_supplier_order_order_id` (`order_id`),
  KEY `supplier_order_item_productid_80a1d4bd_fk_products_productid` (`productid`),
  KEY `supplier_order_item_supplierproductid_64f4f387_fk_supplier_` (`supplierproductid`),
  CONSTRAINT `supplier_order_item_order_id_7f24fe80_fk_supplier_order_order_id` FOREIGN KEY (`order_id`) REFERENCES `supplier_order` (`order_id`),
  CONSTRAINT `supplier_order_item_productid_80a1d4bd_fk_products_productid` FOREIGN KEY (`productid`) REFERENCES `products` (`productid`),
  CONSTRAINT `supplier_order_item_supplierproductid_64f4f387_fk_supplier_` FOREIGN KEY (`supplierproductid`) REFERENCES `supplier_product` (`id`)
) ENGINE=InnoDB AUTO_INCREMENT=27 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
```

---

### 17. `supplierbill`
**Purpose**: Supplier purchase bills, debit notes, invoice PDFs, payments, and ledger balances for stores.

| Column Name | Data Type | Nullable | Key | Default | Foreign Key Reference / Constraints |
|---|---|---|---|---|---|
| `supplierbillid` | `int` | **NOT NULL** | **PRI** | - | `auto_increment` |
| `supplierid` | `int` | **NOT NULL** | **MUL** | - | **FK**: -> `supplier`(`supplierid`) [ON DELETE NO ACTION] |
| `supplierbillno` | `varchar(50)` | **NOT NULL** | - | - | - |
| `supplierbilldate` | `date` | **NOT NULL** | - | - | - |
| `supplierbillamount` | `decimal(18,2)` | **NOT NULL** | - | - | - |
| `supplierbillduedate` | `date` | NULL | - | - | - |
| `paidamount` | `decimal(18,2)` | NULL | - | `0.00` | - |
| `status` | `varchar(20)` | NULL | - | `Unpaid` | - |
| `companyid` | `int` | NULL | **MUL** | - | **FK**: -> `company`(`companyid`) [ON DELETE SET NULL] |
| `billpdfpath` | `text` | NULL | - | - | - |
| `narration` | `longtext` | NULL | - | - | - |
| `supplierbilltype` | `varchar(50)` | NULL | - | - | - |
| `balance` | `decimal(18,2)` | NULL | - | - | - |
| `sid` | `int` | NULL | - | - | - |

```sql
CREATE TABLE IF NOT EXISTS `supplierbill` (
  `supplierbillid` int NOT NULL AUTO_INCREMENT,
  `supplierid` int NOT NULL,
  `supplierbillno` varchar(50) NOT NULL,
  `supplierbilldate` date NOT NULL,
  `supplierbillamount` decimal(18,2) NOT NULL,
  `supplierbillduedate` date DEFAULT NULL,
  `paidamount` decimal(18,2) DEFAULT '0.00',
  `status` varchar(20) DEFAULT 'Unpaid',
  `companyid` int DEFAULT NULL,
  `billpdfpath` text,
  `narration` longtext,
  `supplierbilltype` varchar(50) DEFAULT NULL,
  `balance` decimal(18,2) DEFAULT NULL,
  `sid` int DEFAULT NULL,
  PRIMARY KEY (`supplierbillid`),
  KEY `companyid` (`companyid`),
  KEY `supplierbill_supplierid_de3ca8d5_fk_supplier_supplierid` (`supplierid`),
  CONSTRAINT `supplierbill_ibfk_1` FOREIGN KEY (`supplierid`) REFERENCES `supplier` (`supplierid`) ON DELETE CASCADE,
  CONSTRAINT `supplierbill_ibfk_2` FOREIGN KEY (`companyid`) REFERENCES `company` (`companyid`) ON DELETE SET NULL,
  CONSTRAINT `supplierbill_supplierid_de3ca8d5_fk_supplier_supplierid` FOREIGN KEY (`supplierid`) REFERENCES `supplier` (`supplierid`)
) ENGINE=InnoDB AUTO_INCREMENT=77 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
```

---

### 18. `customerbill`
**Purpose**: Detailed customer bills/invoices, credit notes, payments, and outstanding balances per customer.

| Column Name | Data Type | Nullable | Key | Default | Foreign Key Reference / Constraints |
|---|---|---|---|---|---|
| `customerbillid` | `int` | **NOT NULL** | **PRI** | - | `auto_increment` |
| `customerid` | `int` | **NOT NULL** | **MUL** | - | **FK**: -> `customer`(`customerid`) [ON DELETE CASCADE] |
| `customerbillno` | `varchar(50)` | **NOT NULL** | - | - | - |
| `customerbilldate` | `date` | **NOT NULL** | - | - | - |
| `customerbillamount` | `decimal(18,2)` | **NOT NULL** | - | - | - |
| `customerbillduedate` | `date` | NULL | - | - | - |
| `paidamount` | `decimal(18,2)` | NULL | - | `0.00` | - |
| `status` | `varchar(20)` | NULL | - | `Unpaid` | - |
| `companyid` | `int` | NULL | **MUL** | - | **FK**: -> `company`(`companyid`) [ON DELETE SET NULL] |
| `billpdfpath` | `text` | NULL | - | - | - |
| `narration` | `longtext` | NULL | - | - | - |
| `customerbilltype` | `varchar(50)` | NULL | - | - | - |
| `balance` | `decimal(18,2)` | NULL | - | - | - |
| `cid` | `int` | NULL | - | - | - |

```sql
CREATE TABLE IF NOT EXISTS `customerbill` (
  `customerbillid` int NOT NULL AUTO_INCREMENT,
  `customerid` int NOT NULL,
  `customerbillno` varchar(50) NOT NULL,
  `customerbilldate` date NOT NULL,
  `customerbillamount` decimal(18,2) NOT NULL,
  `customerbillduedate` date DEFAULT NULL,
  `paidamount` decimal(18,2) DEFAULT '0.00',
  `status` varchar(20) DEFAULT 'Unpaid',
  `companyid` int DEFAULT NULL,
  `billpdfpath` text,
  `narration` longtext,
  `customerbilltype` varchar(50) DEFAULT NULL,
  `balance` decimal(18,2) DEFAULT NULL,
  `cid` int DEFAULT NULL,
  PRIMARY KEY (`customerbillid`),
  KEY `companyid` (`companyid`),
  KEY `customerbill_customerid_3d432471_fk_customer_customerid` (`customerid`),
  CONSTRAINT `customerbill_customerid_3d432471_fk_customer_customerid` FOREIGN KEY (`customerid`) REFERENCES `customer` (`customerid`),
  CONSTRAINT `customerbill_ibfk_1` FOREIGN KEY (`customerid`) REFERENCES `customer` (`customerid`) ON DELETE CASCADE,
  CONSTRAINT `customerbill_ibfk_2` FOREIGN KEY (`companyid`) REFERENCES `company` (`companyid`) ON DELETE SET NULL
) ENGINE=InnoDB AUTO_INCREMENT=131 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
```

---

### 19. `commitment`
**Purpose**: Due date extension commitments and payment scheduling for supplier purchase bills.

| Column Name | Data Type | Nullable | Key | Default | Foreign Key Reference / Constraints |
|---|---|---|---|---|---|
| `commitment_id` | `int` | **NOT NULL** | **PRI** | - | `auto_increment` |
| `bill_no` | `varchar(100)` | **NOT NULL** | **MUL** | - | - |
| `supplierbillid` | `int` | NULL | - | - | - |
| `company_id` | `int` | NULL | - | - | - |
| `supplier_id` | `int` | NULL | - | - | - |
| `previous_due_date` | `varchar(50)` | **NOT NULL** | - | - | - |
| `new_due_date` | `varchar(50)` | **NOT NULL** | - | - | - |
| `bill_due_date` | `date` | NULL | - | - | - |
| `extension_days` | `int` | **NOT NULL** | - | - | - |
| `narration` | `varchar(500)` | NULL | - | - | - |
| `created_at` | `datetime(6)` | **NOT NULL** | - | - | - |
| `updated_at` | `datetime(6)` | **NOT NULL** | - | - | - |

```sql
CREATE TABLE IF NOT EXISTS `commitment` (
  `commitment_id` int NOT NULL AUTO_INCREMENT,
  `bill_no` varchar(100) COLLATE utf8mb4_unicode_ci NOT NULL,
  `supplierbillid` int DEFAULT NULL,
  `company_id` int DEFAULT NULL,
  `supplier_id` int DEFAULT NULL,
  `previous_due_date` varchar(50) COLLATE utf8mb4_unicode_ci NOT NULL,
  `new_due_date` varchar(50) COLLATE utf8mb4_unicode_ci NOT NULL,
  `bill_due_date` date DEFAULT NULL,
  `extension_days` int NOT NULL,
  `narration` varchar(500) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `created_at` datetime(6) NOT NULL,
  `updated_at` datetime(6) NOT NULL,
  PRIMARY KEY (`commitment_id`),
  KEY `commitment_bill_no_ef5c0416` (`bill_no`)
) ENGINE=InnoDB AUTO_INCREMENT=17 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
```

---

### 20. `conversation`
**Purpose**: Real-time chat conversation threads between Store <-> Retail Customer or Store <-> Supplier Executive.

| Column Name | Data Type | Nullable | Key | Default | Foreign Key Reference / Constraints |
|---|---|---|---|---|---|
| `id` | `int` | **NOT NULL** | **PRI** | - | `auto_increment` |
| `created_at` | `datetime(6)` | **NOT NULL** | - | - | - |
| `updated_at` | `datetime(6)` | **NOT NULL** | - | - | - |
| `companyid` | `int` | **NOT NULL** | **MUL** | - | **FK**: -> `company`(`companyid`) [ON DELETE NO ACTION] |
| `endsuerid` | `int` | NULL | **MUL** | - | **FK**: -> `enduser`(`endsuerid`) [ON DELETE NO ACTION] |
| `executiveid` | `int` | NULL | **MUL** | - | **FK**: -> `supplier_executive`(`executiveid`) [ON DELETE SET NULL] |
| `conversation_type` | `varchar(50)` | **NOT NULL** | - | `customer` | - |

```sql
CREATE TABLE IF NOT EXISTS `conversation` (
  `id` int NOT NULL AUTO_INCREMENT,
  `created_at` datetime(6) NOT NULL,
  `updated_at` datetime(6) NOT NULL,
  `companyid` int NOT NULL,
  `endsuerid` int DEFAULT NULL,
  `executiveid` int DEFAULT NULL,
  `conversation_type` varchar(50) COLLATE utf8mb4_unicode_ci NOT NULL DEFAULT 'customer',
  PRIMARY KEY (`id`),
  KEY `conversation_endsuerid_ec532ed7_fk_enduser_endsuerid` (`endsuerid`),
  KEY `fk_conversation_executive` (`executiveid`),
  KEY `idx_conversation_companyid` (`companyid`),
  CONSTRAINT `conversation_companyid_6766f11c_fk_company_companyid` FOREIGN KEY (`companyid`) REFERENCES `company` (`companyid`),
  CONSTRAINT `conversation_endsuerid_ec532ed7_fk_enduser_endsuerid` FOREIGN KEY (`endsuerid`) REFERENCES `enduser` (`endsuerid`),
  CONSTRAINT `fk_conversation_executive` FOREIGN KEY (`executiveid`) REFERENCES `supplier_executive` (`executiveid`) ON DELETE SET NULL
) ENGINE=InnoDB AUTO_INCREMENT=45 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
```

---

### 21. `chat_message`
**Purpose**: Individual chat messages supporting Text, Voice Audio with Waveforms, Photos, and Order status.

| Column Name | Data Type | Nullable | Key | Default | Foreign Key Reference / Constraints |
|---|---|---|---|---|---|
| `id` | `int` | **NOT NULL** | **PRI** | - | `auto_increment` |
| `sender_type` | `varchar(20)` | **NOT NULL** | - | - | - |
| `text_content` | `longtext` | NULL | - | - | - |
| `audio_file` | `varchar(100)` | NULL | - | - | - |
| `is_read` | `tinyint(1)` | **NOT NULL** | - | - | - |
| `timestamp` | `datetime(6)` | **NOT NULL** | - | - | - |
| `conversation_id` | `int` | **NOT NULL** | **MUL** | - | **FK**: -> `conversation`(`id`) [ON DELETE NO ACTION] |
| `order_status` | `varchar(20)` | **NOT NULL** | - | - | - |
| `duration` | `int` | NULL | - | - | - |
| `waveform` | `longtext` | NULL | - | - | - |
| `image_file` | `varchar(100)` | NULL | - | - | - |

```sql
CREATE TABLE IF NOT EXISTS `chat_message` (
  `id` int NOT NULL AUTO_INCREMENT,
  `sender_type` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL,
  `text_content` longtext COLLATE utf8mb4_unicode_ci,
  `audio_file` varchar(100) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  `is_read` tinyint(1) NOT NULL,
  `timestamp` datetime(6) NOT NULL,
  `conversation_id` int NOT NULL,
  `order_status` varchar(20) COLLATE utf8mb4_unicode_ci NOT NULL,
  `duration` int DEFAULT NULL,
  `waveform` longtext COLLATE utf8mb4_unicode_ci,
  `image_file` varchar(100) COLLATE utf8mb4_unicode_ci DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `chat_message_conversation_id_a1207bf4_fk_conversation_id` (`conversation_id`),
  CONSTRAINT `chat_message_conversation_id_a1207bf4_fk_conversation_id` FOREIGN KEY (`conversation_id`) REFERENCES `conversation` (`id`)
) ENGINE=InnoDB AUTO_INCREMENT=182 DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
```

---

## 🚀 3. How to Execute / Pass to Your Developer

1. **Raw SQL Script**: The complete, executable DDL script is saved directly in [database_schema.sql](file:///c:/Users/AJIL/Downloads/app1/database_schema.sql).
2. **Execution Command** via MySQL CLI:
   ```bash
   mysql -u root -p mydb < database_schema.sql
   ```
3. **GUI Import**: Open [database_schema.sql](file:///c:/Users/AJIL/Downloads/app1/database_schema.sql) in **DBeaver**, **MySQL Workbench**, **Navicat**, or **phpMyAdmin** and execute all statements.
4. **Dependency Sequence**: The tables in [database_schema.sql](file:///c:/Users/AJIL/Downloads/app1/database_schema.sql) are ordered strictly by foreign key dependency (Base Lookups -> Master Entities -> Relational/Transactional Tables), guaranteeing zero foreign key constraint errors during creation.