# Product Catalog & B2B Supply Chain System Documentation

> [!NOTE]
> This document provides a complete technical overview of the system architecture, database schema, entity relationships, user credentials, store directories, multi-store supplier connections, and product supplier mappings.

## 1. System Overview & Technology Stack
- **Backend Framework**: Django 5.1 / Python 3.13
- **Database**: PostgreSQL (`mydb` on `localhost:5432`)
- **Frontend App**: Flutter 3.x (`d:\app1\lib`)
- **Core Capabilities**: Multi-tenant B2B Product Catalog, Multi-Store Supplier Connections, Field Executive Beat Plan & Take Order Management, Real-time Customer Billing & Orders.

---
## 2. Database Schema & Relational Structure

### Primary Database Tables & Foreign Key Dependencies

| Table Name | Primary Key | Description & Foreign Keys |
|---|---|---|
| `company` | `companyid` | Stores retail stores/companies. Linked to `companycategory` (`companycategoryid`). |
| `users` | `userid` | Store Manager / Company login accounts. Linked to `company` (`companyid`). |
| `enduser` | `endsuerid` | End-customer accounts for chat/ordering. |
| `companycategory` | `companycategoryid` | Categories for retail stores (e.g. Grocery, Bakery, Supermarket). |
| `productcategory` | `productcategoryid` | Categories for products (e.g. Dairy, Bakery, Electronics, Beverages). |
| `productunit` | `productunitid` | Measurement units (e.g. Pcs, Kg, Litre, Packet, Box). |
| `products` | `productid` | Product catalog items. Linked to `company` (`companyid`), `users` (`userid`), `productcategory` (`productcategoryid`), `productunit` (`productunitid`). |
| `supplier` | `supplierid` | B2B Supplier records associated with specific stores (`companyid`). |
| `supplieruser` | `supplieruserid` | Onboarded Supplier login accounts. Linked to base `supplier` (`supplierid`). |
| `supplier_product` | `id` | Maps products offered by specific suppliers to companies (`supplierid`, `companyid`, `productid`). |
| `supplier_manager` | `manager_id` | Field sales managers for suppliers. Linked to `supplieruser` (`supplier_user_id`). |
| `supplier_executive` | `executiveid` | Sales executives under a supplier manager. Linked to `supplier_manager` (`manager_id`). |
| `executive_allocation` | `allocation_id` | Allocates sales executives to visit specific stores (`executive_id`, `company_id`). |
| `supplier_order` | `order_id` | Orders placed by executives or stores. Linked to `companyid`, `supplierid`, `executive_id`. |
| `supplier_order_item` | `item_id` | Items within a supplier order. Linked to `order_id`, `productid`. |

---
## 3. System Login Credentials Directory

> [!IMPORTANT]
> All user account passwords across the system have been standardly set to **`1234`**.

### A. Company / Store Accounts (`users` Table)
| User ID | Username | Password | Company Name | Company ID |
|---|---|---|---|---|
| #1 | `angallery` | `1234` | AN Gallery | #1 |
| #2 | `navas` | `1234` | Navas Bakers | #2 |
| #3 | `alsuper` | `1234` | AI Supermart | #3 |
| #4 | `western` | `1234` | Western Mart | #4 |
| #5 | `calvino` | `1234` | Calvino Mart | #6 |

### B. Onboarded Supplier Accounts (`supplieruser` Table)
| Supplier User ID | Supplier Name | Username | Password | Phone | GST Number |
|---|---|---|---|---|---|
| #1 | ABC Traders | `abctraders` | `1234` | 9876543210 | `32ABCDE1234F1Z1` |
| #2 | Malabar Flour & Bakery Go | `malabarbakers` | `1234` | 9876543212 | `32ABCDE1234F1Z3` |
| #3 | Kerala Grains & Pulses Wh | `keralagrains` | `1234` | 9876543214 | `32ABCDE1234F1Z5` |
| #4 | Metro Confectionery & Swe | `metrosweets` | `1234` | 9876543216 | `32ABCDE1234F1Z7` |
| #5 | GreenCare Household Hygie | `greencare` | `1234` | 9876543218 | `32ABCDE1234F1Z9` |

### C. End-User Accounts (`enduser` Table)
| End-User ID | Username | Password | Phone | Email |
|---|---|---|---|---|
| #1 | `ajil321` | `1234` | 8045326980 | ajil321@gmail.com |
| #2 | `Goutham` | `1234` | 7306616715 | gouthamtktkt@gmail.com |
| #3 | `rahul` | `1234` | 8045235690 | raa.com |

---
## 4. Retail Stores Directory & Connected Suppliers

### Store #1: **AN Gallery**
- **Category**: Mobile & Electronics
- **Address**: Aranattukara,Thrissur
- **Phone**: 8078923591
- **Connected Onboarded Suppliers**: Metro Confectionery & Sweets, GreenCare Household Hygiene, ABC Traders

### Store #2: **Navas Bakers**
- **Category**: Bakery
- **Address**: Chirakkal,Kunnamkulam
- **Phone**: 8078923592
- **Connected Onboarded Suppliers**: Metro Confectionery & Sweets, ABC Traders, Malabar Flour & Bakery Goods

### Store #3: **AI Supermart**
- **Category**: Stationary
- **Address**: Pathanamthitta
- **Phone**: 8078923593
- **Connected Onboarded Suppliers**: Kerala Grains & Pulses Wholesale, GreenCare Household Hygiene, ABC Traders, Malabar Flour & Bakery Goods

### Store #4: **Western Mart**
- **Category**: Bakery
- **Address**: Kunnamkulam
- **Phone**: 8078923594
- **Connected Onboarded Suppliers**: Kerala Grains & Pulses Wholesale, Metro Confectionery & Sweets, Malabar Flour & Bakery Goods

### Store #6: **Calvino Mart**
- **Category**: Stationary
- **Address**: Thopinmoola,Thrissur
- **Phone**: 8078923595
- **Connected Onboarded Suppliers**: Kerala Grains & Pulses Wholesale, GreenCare Household Hygiene

---
## 5. Suppliers Directory & Multi-Store Connections

An onboarded supplier can be connected to **multiple retail stores**. When an executive under a supplier logs in, they can visit and take orders across all connected stores:

### Supplier: **ABC Traders** (`abctraders`)
- **Supplier User ID**: #1
- **Login Credentials**: Username: `abctraders` | Password: `1234`
- **GST Number**: `32ABCDE1234F1Z1`
- **Phone**: 9876543210
- **Address**: MG Road, Ernakulam
- **Connected Retail Stores**: AN Gallery (SuppID #1), Navas Bakers (SuppID #11), AI Supermart (SuppID #12)

### Supplier: **Malabar Flour & Bakery Go** (`malabarbakers`)
- **Supplier User ID**: #2
- **Login Credentials**: Username: `malabarbakers` | Password: `1234`
- **GST Number**: `32ABCDE1234F1Z3`
- **Phone**: 9876543212
- **Address**: Moyinkutty Vaidyar Street, Kozhikode
- **Connected Retail Stores**: Navas Bakers (SuppID #3), AI Supermart (SuppID #13), Western Mart (SuppID #14)

### Supplier: **Kerala Grains & Pulses Wh** (`keralagrains`)
- **Supplier User ID**: #3
- **Login Credentials**: Username: `keralagrains` | Password: `1234`
- **GST Number**: `32ABCDE1234F1Z5`
- **Phone**: 9876543214
- **Address**: Swaraj Round, Thrissur
- **Connected Retail Stores**: AI Supermart (SuppID #5), Calvino Mart (SuppID #15), Western Mart (SuppID #16)

### Supplier: **Metro Confectionery & Swe** (`metrosweets`)
- **Supplier User ID**: #4
- **Login Credentials**: Username: `metrosweets` | Password: `1234`
- **GST Number**: `32ABCDE1234F1Z7`
- **Phone**: 9876543216
- **Address**: Statue Junction, Thiruvananthapuram
- **Connected Retail Stores**: Western Mart (SuppID #7), Navas Bakers (SuppID #17), AN Gallery (SuppID #19)

### Supplier: **GreenCare Household Hygie** (`greencare`)
- **Supplier User ID**: #5
- **Login Credentials**: Username: `greencare` | Password: `1234`
- **GST Number**: `32ABCDE1234F1Z9`
- **Phone**: 9876543218
- **Address**: KK Road, Kottayam
- **Connected Retail Stores**: Calvino Mart (SuppID #9), AI Supermart (SuppID #18), AN Gallery (SuppID #20)

---
## 6. Store Catalogs & Product Supplier Mappings (No Pricing)

Below is the complete breakdown of every store's product catalog and the suppliers offering each product:

### Store: **AN Gallery** (Company ID #1)

| Product ID | Product Name | Category | Unit | Supplying Suppliers | Setup Type |
|---|---|---|---|---|---|
| #2 | **Wireless Earbuds Pro** | Mobile & Electronics | Pcs | ABC Traders, Global Electronics Supplies, GreenCare Household Hygiene, Metro Confectionery & Sweets | **Multi-Supplier Test** |
| #3 | **Fast Charging Cable Type-C** | Mobile & Electronics | Pcs | ABC Traders, Global Electronics Supplies, GreenCare Household Hygiene, Metro Confectionery & Sweets | **Multi-Supplier Test** |
| #4 | **Bluetooth Mini Speaker** | Mobile & Electronics | Pcs | ABC Traders, Global Electronics Supplies, GreenCare Household Hygiene, Metro Confectionery & Sweets | **Multi-Supplier Test** |
| #5 | **Executive Leather Notebook** | Stationary | Pcs | ABC Traders, GreenCare Household Hygiene, Metro Confectionery & Sweets | **Multi-Supplier Test** |
| #6 | **Ergonomic Gel Pen Set (Pack of 5)** | Stationary | Box | ABC Traders, GreenCare Household Hygiene, Metro Confectionery & Sweets | **Multi-Supplier Test** |

### Store: **Navas Bakers** (Company ID #2)

| Product ID | Product Name | Category | Unit | Supplying Suppliers | Setup Type |
|---|---|---|---|---|---|
| #7 | **Fresh Milk Bread 400g** | Bakery | Packet | ABC Traders, Malabar Flour & Bakery Goods, Metro Confectionery & Sweets | **Multi-Supplier Test** |
| #8 | **Butter Chocolate Cake 500g** | Bakery | Pcs | ABC Traders, Malabar Flour & Bakery Goods, Metro Confectionery & Sweets | **Multi-Supplier Test** |
| #9 | **Choco Chip Cookies 250g** | Bakery | Box | ABC Traders, Malabar Flour & Bakery Goods, Metro Confectionery & Sweets | **Multi-Supplier Test** |
| #10 | **Vanilla Muffin (Pack of 4)** | Bakery | Box | ABC Traders, Malabar Flour & Bakery Goods, Metro Confectionery & Sweets, Royal Dairy & Agro Industries | **Multi-Supplier Test** |
| #11 | **Crispy Butter Croissant** | Bakery | Pcs | ABC Traders, Malabar Flour & Bakery Goods, Metro Confectionery & Sweets, Royal Dairy & Agro Industries | **Multi-Supplier Test** |

### Store: **AI Supermart** (Company ID #3)

| Product ID | Product Name | Category | Unit | Supplying Suppliers | Setup Type |
|---|---|---|---|---|---|
| #12 | **Premium Basmati Rice 5kg** | Grains & Pulses | Kg | ABC Traders, GreenCare Household Hygiene, Kerala Grains & Pulses Wholesale, Malabar Flour & Bakery Goods | **Multi-Supplier Test** |
| #13 | **Refined Sunflower Oil 1L** | Oils & Fats | Litre | ABC Traders, GreenCare Household Hygiene, Kerala Grains & Pulses Wholesale, Malabar Flour & Bakery Goods | **Multi-Supplier Test** |
| #14 | **Natural Green Tea 250g** | Beverages | Box | ABC Traders, Coastal Spice & Beverages, GreenCare Household Hygiene, Kerala Grains & Pulses Wholesale, Malabar Flour & Bakery Goods | **Multi-Supplier Test** |
| #15 | **Organic Wheat Flour (Atta) 5kg** | Groceries | Kg | ABC Traders, GreenCare Household Hygiene, Kerala Grains & Pulses Wholesale, Malabar Flour & Bakery Goods | **Multi-Supplier Test** |
| #16 | **Instant Filter Coffee Powder 200g** | Beverages | Packet | ABC Traders, Coastal Spice & Beverages, GreenCare Household Hygiene, Kerala Grains & Pulses Wholesale, Malabar Flour & Bakery Goods | **Multi-Supplier Test** |

### Store: **Western Mart** (Company ID #4)

| Product ID | Product Name | Category | Unit | Supplying Suppliers | Setup Type |
|---|---|---|---|---|---|
| #17 | **Dark Chocolate Bar 100g** | Chocolates | Pcs | Kerala Grains & Pulses Wholesale, Malabar Flour & Bakery Goods, Metro Confectionery & Sweets | **Multi-Supplier Test** |
| #18 | **Almond & Raisin Chocolate 150g** | Chocolates | Pcs | Kerala Grains & Pulses Wholesale, Malabar Flour & Bakery Goods, Metro Confectionery & Sweets | **Multi-Supplier Test** |
| #19 | **Moisturizing Body Wash 250ml** | Personal Care | Pcs | Kerala Grains & Pulses Wholesale, Malabar Flour & Bakery Goods, Metro Confectionery & Sweets, Supreme Personal Care Distributors | **Multi-Supplier Test** |
| #20 | **Herbal Shampoo 300ml** | Personal Care | Pcs | Kerala Grains & Pulses Wholesale, Malabar Flour & Bakery Goods, Metro Confectionery & Sweets, Supreme Personal Care Distributors | **Multi-Supplier Test** |
| #21 | **Potato Chips Cream & Onion 100g** | Packets | Packet | Kerala Grains & Pulses Wholesale, Malabar Flour & Bakery Goods, Metro Confectionery & Sweets | **Multi-Supplier Test** |

### Store: **Calvino Mart** (Company ID #6)

| Product ID | Product Name | Category | Unit | Supplying Suppliers | Setup Type |
|---|---|---|---|---|---|
| #22 | **Fresh Farm Cow Milk 1L** | Dairy | Litre | Apex FMCG Merchants, GreenCare Household Hygiene, Kerala Grains & Pulses Wholesale | **Multi-Supplier Test** |
| #23 | **Pure Cow Ghee 500ml** | Dairy | Litre | Apex FMCG Merchants, GreenCare Household Hygiene, Kerala Grains & Pulses Wholesale | **Multi-Supplier Test** |
| #24 | **Antibacterial Dishwash Gel 500ml** | Household | Pcs | GreenCare Household Hygiene, Kerala Grains & Pulses Wholesale | **Multi-Supplier Test** |
| #25 | **Multi-Surface Liquid Cleaner 1L** | Home Care | Litre | GreenCare Household Hygiene, Kerala Grains & Pulses Wholesale | **Multi-Supplier Test** |
| #26 | **Fabric Softener & Conditioner 1L** | Home Care | Litre | GreenCare Household Hygiene, Kerala Grains & Pulses Wholesale | **Multi-Supplier Test** |
