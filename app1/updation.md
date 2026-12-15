# System Redesign & Updation Tracker

This document tracks all agreed requirements, architecture decisions, and design changes for the new system before any code implementation begins.

---

## Agreed Updates & Requirements

### 1. Currency Redesign: Coins $\to$ Tokens
* **Decision:** Replace the entire **"Frontlly Coins"** concept with **"Tokens"**.
* **Reasoning:** Transition from casual game-like coins to professional utility tokens/credits suitable for B2B business operations.
* **Scope of Change (When Approved for Implementation):**
  * Rebrand terminology across the UI (badges, modals, cards, transaction histories).
  * Update database models and fields (from `coins_balance` to `token_balance` or unified token schema).
  * Update Flutter services (`wallet_service.dart`, `commitment_service.dart`, etc.) and Django API endpoints.
* **Status:** 📝 Recorded & Pending Approval for Implementation.

---

### 2. Token Pricing & Exchange Rate
* **Decision:** Base exchange rate is **₹100 = 2,000 Tokens** (i.e. **₹1 = 20 Tokens**, or **1 Token = ₹0.05**).
* **Reasoning:** Establishes a concrete, predictable real-money relationship for Tokens, allowing users to hold substantial token balances affordably.
* **Standard Recharge Pack Tiers (Based on this Rate):**
  * **₹25** $\to$ **500 Tokens**
  * **₹50** $\to$ **1,000 Tokens**
  * **₹100** $\to$ **2,000 Tokens** (Base standard pack)
  * **₹250** $\to$ **5,000 Tokens**
  * **₹500** $\to$ **10,000 Tokens**
* **Impact on System Costs (e.g. Bill Due Date Extension):**
  * 100 Tokens = ₹5.00
  * 500 Tokens = ₹25.00
  * 1,000 Tokens = ₹50.00
  * 2,000 Tokens = ₹100.00
* **Status:** 📝 Recorded & Pending Approval for Implementation.

---

### 3. Recharge Packs Structure & Multi-Role Availability
* **Primary Utility:** Tokens will be used for locking transactions, commitments, and order guarantees.
* **Recharge Options (Strictly 3 Tiers):**
  * Minimum starting pack is **₹100**.
  * Keep the recharge selection simple and clean with exactly 3 options showing the Rupee amount alongside the matching Token count:
    1. **Tier 1 (Minimum):** **₹100** $\to$ **2,000 Tokens**
    2. **Tier 2:** **₹250** $\to$ **5,000 Tokens**
    3. **Tier 3 (Maximum):** **₹500** $\to$ **10,000 Tokens**
* **Cross-Role Availability:**
  * The Token Wallet & Recharge modal with these 3 tiers must be available for all 3 user roles:
    1. **Company**
    2. **Supplier**
    3. **End User (Customer)**
* **Status:** 📝 Recorded & Pending Approval for Implementation.

---

### 4. Customer Order Confirmation & Token Lock Flow
* **Order Lock Mechanism (Customer $\to$ Company):**
  * When a Customer (End User) places an order and the Company accepts and confirms the bill amount (e.g. ₹500):
  * The required lock tokens equal the bill amount in numbers:
    * **₹500 Bill** $\to$ **500 Tokens** required to lock and confirm the order.
    * **₹1,000 Bill** $\to$ **1,000 Tokens** required to lock and confirm the order.
* **Real-Money Economics of the Lock:**
  * Because 1 Token = ₹0.05 (from Update #2), locking **500 Tokens** represents only **₹25** of real monetary commitment for a ₹500 order (exactly 5% commitment).
  * This is gentle on the customer yet prevents fake orders and frivolous cancellations.
* **Token Transfer & Non-Refundability:**
  * The locked tokens are **currently non-refundable**.
  * When the customer confirms and locks the order, the tokens are transferred/credited to the Company.
* **Store Fulfillment Lifecycle (Store Pickup):**
  1. Customer locks the order with tokens.
  2. Company receives the tokens and starts **Packing**.
  3. Company finishes packing and marks **Packed / Ready for Pickup**.
  4. Customer visits the store, collects the items, and the order is marked **Completed / Picked Up**.
* **Status:** 📝 Recorded & Pending Approval for Implementation.

---

### 5. Order Fulfillment Model: In-Store Pickup / Self-Collection
* **Core Rule:** **No Home Delivery / No "Out for Delivery"**.
  * The Frontlly platform operates on an **in-store pickup / counter collection model**.
  * The customer visits the physical shop/store to collect their packed order.
* **Terminology Alignment across App UI & Statuses:**
  * Avoid delivery terms like *"Out for Delivery"*, *"Dispatched"*, or *"Delivery Agent"*.
  * Use store pickup terms:
    * `Order Received` $\to$ `Accepted` $\to$ `Bill Sent` $\to$ `Locked with Tokens` $\to$ `Packed & Ready for Pickup` $\to$ `Completed / Collected`.
* **Status:** 📝 Recorded & Pending Approval for Implementation.

---

### 6. Chat Interface UI Redesign (Tokens & In-Store Pickup)
* **Objective:** Redesign the chat order message cards, action buttons, and status indicators in the chat screen (`chat_screen.dart`) to match the new Token system and in-store pickup lifecycle.
* **Key Chat UI Changes:**
  1. **Order Bill Card in Chat:**
     * Change all "Coin" labels to **"Tokens"** (e.g. *"500 Tokens to Lock Order"*).
     * Show real-value helper: *"500 Tokens (₹25 value) required to lock"*.
     * Display current user token balance with a 1-tap **"Recharge Tokens"** CTA if balance is low.
  2. **Action Buttons / Lifecycle Transitions:**
     * Replace *"Confirm Bill (Pay Coins)"* $\to$ **"Lock Order (500 Tokens)"**.
     * Once locked, the store gets the action button: **"Start Packing"**.
     * When finished packing, store button becomes: **"Mark Packed & Ready for Pickup"** (with optional bill proof photo).
     * When customer collects at store, action becomes: **"Complete / Collected"**.
  3. **Status Badges & Banners in Chat:**
     * Replace old delivery badges with pickup-aligned badges:
       * `[Order Placed]` $\to$ `[Bill Received]` $\to$ `[Locked with Tokens 🔒]` $\to$ `[Packed & Ready for Pickup 🛍️]` $\to$ `[Collected & Completed ✅]`.
     * Remove any legacy delivery/driver references in the chat banner and headers.
* **Status:** 📝 Recorded & Pending Approval for Implementation.

---

### 7. Instant Simulated Recharge (Pre-Production / Testing Mode)
* **Context & Decision:**
  * Real payment gateway integration (Razorpay / UPI / Cards) is deferred until the final production release phase.
  * For current development and testing, token recharge must be **instant and frictionless (simulated)**.
* **Recharge Behavior:**
  * When a user (Customer, Company, or Supplier) selects a pack (₹100 for 2,000 Tokens, ₹250 for 5,000 Tokens, or ₹500 for 10,000 Tokens) and taps **"Recharge"**:
    1. The API immediately adds the chosen tokens to the user's wallet.
    2. A success modal/dialog appears: *"Recharge Successful! +X Tokens added to your wallet"*.
    3. The wallet balance updates in real-time across the app.
* **Benefits for Testing:**
  * Allows unlimited, realistic testing of the entire token locking and commitment lifecycle without requiring credit cards or payment gateway keys.
* **Status:** 📝 Recorded & Pending Approval for Implementation.

---

### 8. Dual-Token Architecture (Standard Tokens vs Premium Tokens)
* **Strategic Division:** The platform will split tokens into two dedicated categories based on transaction tier:
  1. **Standard Tokens (B2C: End User $\leftrightarrow$ Company):**
     * **Audience:** Retail Customers (End Users) and Retail Stores (Companies).
     * **Use Cases:** Order locking, store pickup order guarantees, consumer loyalty.
     * **Recharge Structure:** The 3 tiers defined in Update #3 (₹100 $\to$ 2,000, ₹250 $\to$ 5,000, ₹500 $\to$ 10,000 Tokens).
  2. **Premium Tokens (B2B: Company $\leftrightarrow$ Supplier):**
     * **Audience:** Retail Companies and Wholesale Suppliers.
     * **Use Cases:** **Commitment Due Date Extensions**, wholesale order commitments, B2B credit negotiations.
     * **Recharge Structure:** Dedicated B2B pricing model (to be specified in the next point).
* **Architecture Benefits:**
  * Cleanly separates everyday consumer retail transactions (hundreds of rupees) from high-value wholesale B2B invoices (tens/hundreds of thousands of rupees).
  * Prevents retail consumer token inflation from interfering with wholesale supplier invoice extensions.
* **Status:** 📝 Recorded & Pending Approval for Implementation.

---

### 9. B2B Commitment Due Date Extension Rules (Premium Tokens)
* **Transaction Parties & Flow (Company $\to$ Supplier):**
  * When a retail Company requests a due date extension on a wholesale bill:
  * The required **Premium Tokens** are deducted from the **Company's wallet** and **credited directly to the Supplier's wallet** as compensation for the payment delay!
* **Extension Duration (Gap):**
  * Each extension adds a fixed **10 Days** gap to the due date.
* **Maximum Extensions Limit:**
  * **Strictly 3 Extensions Maximum** per bill (Extension 1, Extension 2, Extension 3).
  * After the 3rd extension (max 30 days total), extension is locked; bill must be settled.
* **Premium Token Calculation Formula (Base = 10% of Bill Amount):**
  * **1st Extension (+10 Days):**
    $$\text{Tokens} = 10\% \text{ of Bill Amount}$$
  * **2nd Extension (+10 Days):**
    Base $+ 20\%$ increase on that base ($10\% \times 1.20$):
    $$\text{Tokens} = \mathbf{12\%} \text{ of Bill Amount}$$
  * **3rd Extension (+10 Days):**
    Base $+ 30\%$ increase on that base ($10\% \times 1.30$):
    $$\text{Tokens} = \mathbf{13\%} \text{ of Bill Amount}$$
* **Example Calculation (for ₹10,000 Supplier Bill):**
  * 1st Extension (+10 days): **1,000 Premium Tokens** (10% of ₹10,000) $\to$ credited to Supplier.
  * 2nd Extension (+10 days): **1,200 Premium Tokens** (12% of ₹10,000) $\to$ credited to Supplier.
  * 3rd Extension (+10 days): **1,300 Premium Tokens** (13% of ₹10,000) $\to$ credited to Supplier.
* **Status:** 📝 Recorded & Pending Approval for Implementation.

---

### 10. Premium Token Pricing & Recharge Structure (B2B)
* **Exchange Rate for Premium Tokens (1:10 Ratio):**
  * **₹100 = 1,000 Premium Tokens** (i.e. **₹1 = 10 Premium Tokens**, or **1 Premium Token = ₹0.10**).
  * *(Compared to Standard Tokens which are 1:20 / ₹100 = 2,000, Premium Tokens carry double the value per unit).*
* **B2B Recharge Tiers (For Companies to buy Premium Tokens):**
  * **Tier 1 (Minimum):** **₹100** $\to$ **1,000 Premium Tokens**
  * **Tier 2:** **₹250** $\to$ **2,500 Premium Tokens**
  * **Tier 3 (Maximum):** **₹500** $\to$ **5,000 Premium Tokens**
* **Real-Money Economics of Commitment Extensions (Complete Picture):**
  * On a **₹10,000 wholesale bill**:
    * **1st Extension (+10 days):** 1,000 Premium Tokens = **₹100 real value** (exactly 1% of bill value).
    * **2nd Extension (+10 days):** 1,200 Premium Tokens = **₹120 real value** (1.2% of bill value).
    * **3rd Extension (+10 days):** 1,300 Premium Tokens = **₹130 real value** (1.3% of bill value).
  * On a **₹50,000 wholesale bill**:
    * **1st Extension (+10 days):** 5,000 Premium Tokens = **₹500 real value**.
  * The supplier receives this exact monetary token balance in their wallet, providing genuine compensation for delayed payment without putting an impossible burden on the company.
* **Status:** 📝 Recorded & Pending Approval for Implementation.

---
