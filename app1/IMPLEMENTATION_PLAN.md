# Dual-Token & In-Store Pickup System: Master Implementation Plan

This implementation plan translates the **10 agreed architectural points** into an exact, step-by-step roadmap. 

As requested, the plan is split into **two balanced 50% phases inside this single document**:
* **Phase 1 (First 50%):** Standard Tokens (B2C), Customer Order Locking, In-Store Pickup Model, and Chat UI Redesign.
* **Phase 2 (Second 50%):** Premium Tokens (B2B), Dual-Wallet Database Architecture, and B2B Commitment Due Date Extensions with Supplier Direct Transfer.

---

## 📊 Summary of System Math & Rules

| Dimension | Phase 1: Standard Tokens (B2C) | Phase 2: Premium Tokens (B2B) |
| :--- | :--- | :--- |
| **Audience** | End User (Customer) $\leftrightarrow$ Company (Store) | Company (Store) $\leftrightarrow$ Supplier (Wholesaler) |
| **Primary Use Cases** | Order locking, pickup guarantee | Bill Due Date Extensions (+10 days/ext) |
| **Exchange Rate** | **₹100 = 2,000 Tokens** (₹1 = 20 Tokens, ₹0.05/token) | **₹100 = 1,000 Tokens** (₹1 = 10 Tokens, ₹0.10/token) |
| **Recharge Tiers** | ₹100 (2k), ₹250 (5k), ₹500 (10k) | ₹100 (1k), ₹250 (2.5k), ₹500 (5k) |
| **Cost Formula** | $1 \text{ Token per } ₹1 \text{ of Bill}$ (₹500 bill = 500 tokens = ₹25) | Ext 1: 10%, Ext 2: 12%, Ext 3: 13% of Bill |
| **Token Transfer** | Customer $\to$ Company (Non-refundable) | Company $\to$ Supplier directly |
| **Lifecycle Model** | In-Store Pickup (Packed $\to$ Ready $\to$ Picked Up) | Max 3 Extensions (10 days each, 30 days max) |

---

# 🚀 PHASE 1 (First 50%): Standard Tokens, In-Store Pickup & Chat UI

### Scope
Covers **Points #1, #2, #3, #4, #5, #6, #7** of the agreed specifications. Focuses on retail customer ordering, instant simulated recharging, and the redesigned store pickup chat flow.

---

### Step 1.1: Rebrand Terminology & Core Constants
* **Objective:** Remove all user-facing references to "Coins" and replace with **"Tokens"** (or "Frontlly Tokens").
* **Files Affected:**
  * `lib/services/wallet_service.dart`
  * `lib/widgets/frontlly_coin_badge.dart` (rebrand to Token badge / modal)
  * `lib/screens/profile_screen.dart`
  * `lib/screens/company/company_profile_screen.dart`
* **Changes:**
  * Define token rate constant: `static const int standardTokensPerRupee = 20;`
  * Update UI strings: `"Coins Balance"` $\to$ `"Token Balance"`, `"Recharge Coins"` $\to$ `"Recharge Tokens"`.

---

### Step 1.2: Instant Simulated Recharge (3 Tiers)
* **Objective:** Implement the clean 3-tier simulated recharge modal across Customer, Company, and Supplier roles.
* **Tier Config:**
  1. `₹100` $\to$ `2,000 Tokens`
  2. `₹250` $\to$ `5,000 Tokens`
  3. `₹500` $\to$ `10,000 Tokens`
* **Files Affected:**
  * `lib/widgets/frontlly_coin_badge.dart` (`FrontllyRechargeModal`)
  * `lib/services/wallet_service.dart` (`WalletService.recharge`)
  * Backend: `products/views/chat_views.py` (`recharge_enduser_wallet`, `recharge_company_wallet`)
* **Behavior:**
  * Modal renders 3 selectable cards with rupee amount and matching token count.
  * Tapping **"Recharge"** triggers simulated backend crediting without payment gateway.
  * Immediate celebration dialog: `"+X Tokens Added Successfully!"`.

---

### Step 1.3: In-Store Pickup Fulfillment Model (Eliminate Delivery Terms)
* **Objective:** Align all order statuses with the physical **In-Store Pickup / Counter Collection** model.
* **Status Enum & Mapping:**
  * `placed` $\to$ Order Placed by customer.
  * `bill_sent` $\to$ Store confirmed items and bill amount.
  * `locked` $\to$ Customer locked order using tokens ($1 \text{ Token} = ₹1 \text{ Bill}$).
  * `packing` $\to$ Store actively assembling the order.
  * `ready_for_pickup` $\to$ Packed and awaiting customer collection at counter.
  * `completed` $\to$ Customer picked up items at the store.
* **Files Affected:**
  * `lib/screens/chat/chat_screen.dart`
  * `lib/screens/chat/order_requests_screen.dart`
  * `lib/screens/order_history_screen.dart`
  * Backend: `products/views/chat_views.py` (`update_order_status`, `company_pack_order`)

---

### Step 1.4: Chat Interface UI Redesign
* **Objective:** Complete revamp of the interactive order card and action buttons inside `chat_screen.dart`.
* **UI Components:**
  1. **Order Bill Card:**
     * Displays: Total Bill Amount (e.g. `₹500`).
     * Required Tokens: `500 Tokens` with subtle helper text: `(₹25 value)`.
     * User's Available Token Balance with a dynamic indicator.
     * Quick 1-tap **"Recharge Tokens"** button if balance < required.
  2. **Action Button Bar:**
     * If Customer & `bill_sent`: Big Button $\to$ **`Lock Order (500 Tokens)`**.
     * Once locked: Tokens transfer to Company wallet (marked non-refundable).
     * If Store & `locked`: Big Button $\to$ **`Start Packing`**.
     * When packed: Store uploads bill slip/photo $\to$ Button: **`Mark Packed & Ready for Pickup 🛍️`**.
     * When customer visits store: Final button $\to$ **`Confirm Order Picked Up ✅`**.
  3. **Chat Status Chips:**
     * `[🔒 Locked with Tokens]` $\to$ `[🛍️ Ready for Pickup]` $\to$ `[✅ Picked Up]`.
* **Testing & Verification for Phase 1:**
  * End-user places ₹500 order $\to$ locks 500 tokens $\to$ company balance increases by 500 tokens $\to$ store marks ready for pickup $\to$ completes pickup.

---

# ⚙️ PHASE 2 (Second 50%): Premium Tokens, Dual Wallets & B2B Extensions

### Scope
Covers **Points #8, #9, #10** of the agreed specifications. Focuses on the B2B wholesale commitment system between Companies and Suppliers.

---

### Step 2.1: Dual-Wallet Database Architecture
* **Objective:** Support both **Standard Tokens** and **Premium Tokens** in the database schema and API payloads.
* **Backend Database Models (`products/models.py`):**
  * `Company`:
    * `standard_tokens_balance` (IntegerField, default=1000)
    * `premium_tokens_balance` (IntegerField, default=500)
  * `Supplieruser` / `Supplier`:
    * `premium_tokens_balance` (IntegerField, default=0)
  * `TokenTransaction` (Upgraded from `CoinTransaction`):
    * `token_type`: `'standard'` | `'premium'`
    * `amount`: Integer
    * `transaction_type`: `'recharge'`, `'order_lock'`, `'commitment_extension'`, `'received_extension'`
    * `source_role`, `source_id`, `destination_role`, `destination_id`
* **API Serialization:**
  * Update `/api/company/wallet/<id>/` and `/api/supplier/wallet/<id>/` to return both `standard_tokens` and `premium_tokens`.

---

### Step 2.2: Premium Token B2B Recharge System
* **Objective:** Dedicated recharge UI and endpoints for Companies to acquire Premium Tokens for bill extensions.
* **Rate & Tiers (1:10 Ratio, 1 Premium Token = ₹0.10):**
  * Tier 1: **₹100** $\to$ **1,000 Premium Tokens**
  * Tier 2: **₹250** $\to$ **2,500 Premium Tokens**
  * Tier 3: **₹500** $\to$ **5,000 Premium Tokens**
* **Files Affected:**
  * Frontend: `lib/widgets/frontlly_coin_badge.dart` (Add tab/switcher for Standard vs Premium Tokens).
  * Backend: `products/views/chat_views.py` (Add `recharge_company_premium_wallet`).

---

### Step 2.3: B2B Commitment Due Date Extension Formula
* **Objective:** Implement the exact 10% base + escalation formula with 10-day gaps and a 3-extension maximum.
* **Formula Implementation (`CommitmentService` in Dart & `supplier_views.py` in Django):**
  ```dart
  static int calcPremiumExtensionTokens({
    required double billAmount,
    required int existingExtensionCount, // 0 for 1st ext, 1 for 2nd, 2 for 3rd
  }) {
    if (billAmount <= 0) return 100;
    if (existingExtensionCount >= 3) {
      throw Exception('Maximum 3 extensions reached. Bill must be settled.');
    }

    final double rate = switch (existingExtensionCount) {
      0 => 0.10, // 1st extension: 10%
      1 => 0.12, // 2nd extension: 10% + 20% of base = 12%
      2 => 0.13, // 3rd extension: 10% + 30% of base = 13%
      _ => 0.13,
    };

    return (billAmount * rate).round();
  }
  ```

---

### Step 2.4: Direct Token Transfer to Supplier
* **Objective:** When a Company extends a bill, the deducted Premium Tokens are **credited directly to the Supplier**.
* **Backend Transaction Flow (`products/views/supplier_views.py` $\to$ `bill_commitments_view`):**
  1. Validate bill ownership & check if `extension_count < 3`.
  2. Compute required tokens: `tokens_needed = calc_premium_tokens(bill_amount, extension_count)`.
  3. Verify company `premium_tokens_balance >= tokens_needed`.
  4. Perform atomic transaction:
     * Deduct `tokens_needed` from `Company.premium_tokens_balance`.
     * Credit `tokens_needed` to `Supplier.premium_tokens_balance`.
     * Extend `SupplierBill.supplierbillduedate` by exactly **+10 Days**.
     * Create `Commitment` record with extension history.
     * Record two audit transactions: debit for company, credit for supplier.

---

### Step 2.5: Commitments UI & Roadmap Screen Updates
* **Objective:** Update `commitments_screen.dart` (`_ExtendDueDateBottomSheet`) to reflect the new B2B rules.
* **UI Features:**
  * Fixed duration selector: **`+10 Days`** (with extension count badge `1 of 3`, `2 of 3`, `3 of 3`).
  * Token summary card:
    * `Bill Amount: ₹10,000`
    * `Extension Rate: 10% (1,000 Premium Tokens)`
    * `Tokens will be paid directly to [Supplier Name]`
    * Company Premium Token Balance & 1-tap recharge.
  * If `history.length >= 3`: Action button is disabled with text: *"Maximum 3 Extensions Reached — Please Settle Bill"*.
  * Supplier Commitment View: Supplier sees the extension history and the tokens credited to their account.

---

## 🛠️ Verification & Quality Gates

| Phase | Test Scenario | Expected Outcome |
| :--- | :--- | :--- |
| **Phase 1** | Recharge Standard Tokens (₹100) | Balance increases by +2,000 Standard Tokens instantly. |
| **Phase 1** | Customer locks ₹500 order | 500 Standard Tokens deducted; Store receives tokens; status becomes `locked`. |
| **Phase 1** | Store packs and customer collects | Status moves `locked` $\to$ `packing` $\to$ `ready_for_pickup` $\to$ `completed`. No delivery terms appear. |
| **Phase 2** | Company recharges Premium Tokens (₹100) | Balance increases by +1,000 Premium Tokens. |
| **Phase 2** | Company extends ₹10,000 bill (1st Ext) | +10 days added; 1,000 Premium Tokens deducted from company & credited to supplier. |
| **Phase 2** | Company extends 2nd & 3rd time | 2nd costs 1,200 tokens; 3rd costs 1,300 tokens. 4th attempt is strictly blocked. |
| **Phase 2** | Supplier opens dashboard | Supplier sees credited Premium Tokens in their wallet balance. |

---

*End of Plan. Implementation will begin only upon your explicit confirmation.*
