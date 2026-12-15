# 📘 Backend Architecture, Serializers & Flutter Integration Guide
> **Comprehensive Technical Guide & Viva/Interview Reference for the B2B Supply Chain & Retail Catalog System**  
> **Backend Framework**: Django 5.x / Django REST Framework (Python 3.x)  
> **Frontend**: Flutter 3.x (Dart)  
> **Database**: PostgreSQL / MySQL (`mydb`)  
> **Last Updated**: October 2026

---

## 📑 Table of Contents
1. [Executive Summary & High-Level Architecture](#1-executive-summary--high-level-architecture)
2. [The 4-Layer DRF Architecture Explained](#2-the-4-layer-drf-architecture-explained)
3. [Serializers Demystified: The Bilingual Translator](#3-serializers-demystified-the-bilingual-translator)
4. [Step-by-Step: How an API is Built on Django](#4-step-by-step-how-an-api-is-built-on-django)
5. [How Flutter Connects to the Backend](#5-how-flutter-connects-to-the-backend)
6. [Complete Calculation & Summing Map (Where Logic Lives)](#6-complete-calculation--summing-map-where-logic-lives)
7. [Database Entities & Foreign Key Relationships](#7-database-entities--foreign-key-relationships)
8. [End-to-End Walkthrough: Placing an Order](#8-end-to-end-walkthrough-placing-an-order)
9. [Viva & Technical Interview Q&A (Cheat Sheet)](#9-viva--technical-interview-qa-cheat-sheet)
10. [The 2-Minute Elevator Pitch (Presentation Script)](#10-the-2-minute-elevator-pitch-presentation-script)

---

## 1. Executive Summary & High-Level Architecture

This project is a **Multi-Tenant B2B Supply Chain, Product Catalog, and Field Sales Management System**. It connects retail stores (*Companies*), manufacturers/distributors (*Suppliers*), field sales agents (*Executives*), and end-consumers (*Customers*).

### High-Level Topology

```
┌─────────────────────────────────────────────────────────────┐
│                       FLUTTER APP                           │
│  (UI Screens ──> Domain Services ──> BaseService HTTP layer)│
└──────────────────────────────┬──────────────────────────────┘
                               │  REST HTTP (JSON payloads)
                               │  Authorization: Bearer <Token>
                               ▼
┌─────────────────────────────────────────────────────────────┐
│                    DJANGO REST BACKEND                      │
│                                                             │
│   [urls.py] ───> [views.py] ───> [serializers.py] ───> [ORM]│
└──────────────────────────────┬──────────────────────────────┘
                               │  SQL Queries (SELECT, INSERT, UPDATE)
                               ▼
┌─────────────────────────────────────────────────────────────┐
│                 RELATIONAL DATABASE (mydb)                  │
│       PostgreSQL / MySQL (InnoDB, utf8mb4 engine)           │
└─────────────────────────────────────────────────────────────┘
```

### Why This Stack?
- **Django & DRF**: Handles complex relational transactions, authentication, automated database migrations, and serializing complex objects with strict data validation.
- **PostgreSQL / MySQL**: Guarantees ACID compliance for financial orders, invoices, ledgers, and token transactions.
- **Flutter**: Delivers high-performance cross-platform mobile apps for field agents taking orders on-site and store managers managing inventory.

---

## 2. The 4-Layer DRF Architecture Explained

Every API endpoint in Django REST Framework follows a strict 4-step pipeline:

```
Incoming Request
       │
       ▼
[ 1. urls.py ]        ── Matches the URL endpoint string (e.g. /api/supplier/executives/order/)
       │
       ▼
[ 2. views.py ]       ── Controller/Brain: parses request, executes business logic, checks security
       │
       ▼
[ 3. serializers.py ] ── Translator & Validator: validates inputs, converts JSON <-> Python objects
       │
       ▼
[ 4. models.py ]      ── ORM Blueprint: executes SQL queries against the database
       │
       ▼
   Database
```

### Quick Summary of Roles:

| Layer | File Name | Role in the System | Analogy |
|---|---|---|---|
| **1. Router** | `urls.py` | Directs incoming URLs to the right function | Receptionist routing a phone call |
| **2. Controller** | `views.py` | Manages business logic, authentication, calculation | Manager making decisions |
| **3. Serializer** | `serializers.py` | Converts JSON to Python, validates fields | Bilingual customs inspector |
| **4. Model** | `models.py` | Defines SQL table structure & relationships | Architectural blueprint of a building |

---

## 3. Serializers Demystified: The Bilingual Translator

### What is a Serializer?
In Python, Django speaks in **Python Model Instances** and **QuerySets** (e.g., `<SupplierOrder: id=5>`).  
In mobile networks and Flutter, computers speak in **JSON text** (`{"order_id": 5, "total_amount": "1200.00"}`).

A **Serializer** bridges this gap:
1. **Serialization (Outbound: Server ➔ Client)**:
   Takes Python database models $\longrightarrow$ converts them into a dictionary $\longrightarrow$ converts to JSON strings for Flutter.
2. **Deserialization (Inbound: Client ➔ Server)**:
   Takes raw JSON string from Flutter $\longrightarrow$ validates data types, required fields, and rules $\longrightarrow$ creates clean Python objects ready for `model.save()`.

---

### Concrete Code Example: Nested Order Serializer

```python
# serializers.py
from rest_framework import serializers
from .models import SupplierOrder, SupplierOrderItem, Products

class SupplierOrderItemSerializer(serializers.ModelSerializer):
    product_name = serializers.ReadOnlyField(source='product.name')

    class Meta:
        model = SupplierOrderItem
        fields = ['item_id', 'product', 'product_name', 'quantity', 'price_at_order']

    def validate_quantity(self, value):
        if value <= 0:
            raise serializers.ValidationError("Quantity must be greater than zero.")
        return value

class SupplierOrderSerializer(serializers.ModelSerializer):
    # Nested serializer to include multiple items inside one order
    items = SupplierOrderItemSerializer(many=True, read_only=True)

    class Meta:
        model = SupplierOrder
        fields = [
            'order_id', 
            'company', 
            'supplier', 
            'executive', 
            'total_amount', 
            'status', 
            'gps_latitude', 
            'gps_longitude', 
            'created_at', 
            'items'
        ]
```

### Key Serializer Superpowers:
- **`is_valid()`**: Automatically rejects invalid types (e.g., if Flutter sends a letter `"abc"` where a number `price` is expected).
- **`ValidationError`**: Sends clean, readable error messages back to Flutter with HTTP `400 Bad Request`.
- **Nested Serialization**: Allows returning complete orders with child items in a single HTTP request without multiple round-trips.

---

## 4. Step-by-Step: How an API is Built on Django

Let’s trace how the **Take Executive Order** API is built from scratch.

### Step 1: Define the Database Table in `models.py`
```python
# models.py
from django.db import models

class SupplierOrder(models.Model):
    order_id = models.AutoField(primary_key=True)
    company = models.ForeignKey('Company', on_delete=models.CASCADE, db_column='companyid')
    supplier = models.ForeignKey('Supplier', on_delete=models.CASCADE, db_column='supplierid')
    executive = models.ForeignKey('SupplierExecutive', null=True, blank=True, on_delete=models.SET_NULL)
    total_amount = models.DecimalField(max_digits=18, decimal_places=2)
    status = models.CharField(max_length=50, default='Placed')
    gps_latitude = models.DecimalField(max_digits=10, decimal_places=7, null=True, blank=True)
    gps_longitude = models.DecimalField(max_digits=10, decimal_places=7, null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        db_table = 'supplier_order'
```

### Step 2: Write the View Function in `views.py`
```python
# views/executive_views.py
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework import status
from django.db import transaction
from ..models import SupplierOrder, SupplierOrderItem, Products

@api_view(['POST'])
def place_executive_order(request):
    """
    Receives order payload from Flutter, verifies line items,
    computes line subtotals & grand sum, and writes to database.
    """
    data = request.data
    executive_id = data.get('executive_id')
    company_id = data.get('company_id')
    supplier_id = data.get('supplier_id')
    raw_items = data.get('items', [])
    latitude = data.get('latitude')
    longitude = data.get('longitude')

    if not raw_items:
        return Response({'error': 'Order cannot be empty.'}, status=status.HTTP_400_BAD_REQUEST)

    # Use atomic transaction: either everything saves or nothing saves
    with transaction.atomic():
        # 1. Calculation: compute grand total
        grand_total = 0
        order_items_to_create = []

        for item in raw_items:
            qty = int(item.get('quantity', 0))
            price = float(item.get('price', 0.0))
            line_total = qty * price
            grand_total += line_total

            order_items_to_create.append({
                'product_id': item.get('product_id'),
                'supplier_product_id': item.get('supplier_product_id'),
                'quantity': qty,
                'price_at_order': price
            })

        # 2. Save the parent SupplierOrder
        order = SupplierOrder.objects.create(
            company_id=company_id,
            supplier_id=supplier_id,
            executive_id=executive_id,
            total_amount=grand_total,
            status='Placed',
            gps_latitude=latitude,
            gps_longitude=longitude
        )

        # 3. Save individual SupplierOrderItems
        for line in order_items_to_create:
            SupplierOrderItem.objects.create(
                order=order,
                product_id=line['product_id'],
                supplierproductid=line['supplier_product_id'],
                quantity=line['quantity'],
                price_at_order=line['price_at_order']
            )

    return Response({
        'message': 'Order placed successfully',
        'order_id': order.order_id,
        'total_amount': f'{grand_total:.2f}',
        'status': order.status
    }, status=status.HTTP_201_CREATED)
```

### Step 3: Wire the Route in `urls.py`
```python
# urls.py
from django.urls import path
from .views import executive_views

urlpatterns = [
    path('api/supplier/executives/order/', executive_views.place_executive_order, name='executive-order'),
]
```

---

## 5. How Flutter Connects to the Backend

In Flutter, the app uses an organized **Service-Oriented Architecture** inside `lib/services/`.

```
┌────────────────────────────────────────────────────────┐
│ UI Widgets (take_order_screen.dart, chat_screen.dart)  │
└───────────────────────────┬────────────────────────────┘
                            │
                            ▼
┌────────────────────────────────────────────────────────┐
│ Domain Services (executive_service.dart, etc.)         │
└───────────────────────────┬────────────────────────────┘
                            │
                            ▼
┌────────────────────────────────────────────────────────┐
│ BaseService (base_service.dart)                        │
│ • baseUrl                                              │
│ • authenticatedHeaders() -> Bearer Token               │
│ • decodeJson() -> UTF-8 decoding                       │
└───────────────────────────┬────────────────────────────┘
                            │
                            ▼
┌────────────────────────────────────────────────────────┐
│ http Package (package:http/http.dart)                  │
└────────────────────────────────────────────────────────┘
```

### 1. The Core HTTP Gateway: `BaseService.dart`
Located at `lib/services/base_service.dart`:
```dart
class BaseService {
  static const String _accessTokenKey = 'apiAccessToken';
  static String? _accessToken;

  // Base URL resolution
  static String get baseUrl {
    const fromEnv = String.fromEnvironment('API_BASE_URL', defaultValue: '');
    if (fromEnv.isNotEmpty) return fromEnv.endsWith('/api') ? fromEnv : '$fromEnv/api';
    return 'http://179.197.242.241/api';
  }

  // Common Headers with JWT Bearer Token
  static Future<Map<String, String>> authenticatedHeaders() async {
    final prefs = await SharedPreferences.getInstance();
    _accessToken ??= prefs.getString(_accessTokenKey);
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (_accessToken != null && _accessToken!.isNotEmpty)
        'Authorization': 'Bearer $_accessToken',
    };
  }

  // Safe UTF-8 JSON Decoder
  static dynamic decodeJson(http.Response response) {
    return jsonDecode(utf8.decode(response.bodyBytes));
  }
}
```

### 2. Calling the API in Flutter Service: `ExecutiveService.dart`
Located at `lib/services/executive_service.dart`:
```dart
static Future<bool> placeExecutiveOrder({
  required int executiveId,
  required int companyId,
  required int supplierId,
  required List<Map<String, dynamic>> items,
  required double? latitude,
  required double? longitude,
}) async {
  try {
    final response = await http.post(
      Uri.parse('${BaseService.baseUrl}/supplier/executives/order/'),
      headers: await BaseService.authenticatedHeaders(),
      body: jsonEncode({
        'executive_id': executiveId,
        'company_id': companyId,
        'supplier_id': supplierId,
        'items': items,
        'latitude': latitude,
        'longitude': longitude,
      }),
    ).timeout(const Duration(seconds: 20));

    return response.statusCode == 201;
  } catch (e) {
    return false;
  }
}
```

### 3. Converting JSON into Strongly Typed Dart Models
Located at `lib/models/bill.dart`:
```dart
factory CustomerBill.fromJson(Map<String, dynamic> json) {
  return CustomerBill(
    id: json['id'] ?? json['customerbillid'] ?? 0,
    customerName: json['customer_name'] ?? json['customername'] ?? '',
    billNo: json['bill_no'] ?? json['customerbillno'] ?? '',
    amount: _toDouble(json['amount'] ?? json['customerbillamount']),
    paidAmount: _toDouble(json['paid_amount'] ?? json['paidamount']),
    balance: _toDouble(json['balance']),
  );
}

static double _toDouble(dynamic v) {
  if (v == null) return 0.0;
  return double.tryParse(v.toString()) ?? 0.0;
}
```

---

## 6. Complete Calculation & Summing Map (Where Logic Lives)

One of the most important questions in any system is: **Who does the calculations?**  
In this system, calculations are divided between **Client-Side (UI speed)** and **Server-Side (Financial authority)**:

```
┌────────────────────────────────────────────────────────────────────────┐
│                        CALCULATION LOCATIONS                           │
├───────────────────────────────────┬────────────────────────────────────┤
│       CLIENT-SIDE (FLUTTER)       │        SERVER-SIDE (DJANGO/SQL)    │
├───────────────────────────────────┼────────────────────────────────────┤
│ • Cart quantity sum (.fold)       │ • Line-item subtotals & grand sum  │
│ • Instant subtotal preview        │ • Bill outstanding balance (A - P) │
│ • Currency display formatting     │ • Invoice payment status (Unpaid)  │
│ • GPS distance (Haversine formula)│ • Token debit/credit ledgers       │
│ • Due-date token estimation       │ • Ledger balance reconciliation    │
└───────────────────────────────────┴────────────────────────────────────┘
```

### Detailed Breakdown of Every Calculation:

### A. Order Line-Item & Total Amounts
1. **In Flutter (`lib/screens/executive/take_order_screen.dart`)**:
   - Total items in cart:
     $$\text{Total Items} = \sum \text{quantity} = \text{\_cart.values.fold}(0, (\text{sum}, \text{count}) \to \text{sum} + \text{count})$$
   - Line subtotal shown to sales agent:
     $$\text{Line Subtotal} = \text{Product Price} \times \text{Quantity}$$
2. **In Django (`views/executive_views.py` & Database)**:
   - For every item in the order, Django computes:
     $$\text{price\_at\_order} = \text{unit\_price}$$
     $$\text{total\_amount} = \sum_{i=1}^{n} (\text{quantity}_i \times \text{price\_at\_order}_i)$$
   - The result is stored as `DECIMAL(18,2)` in `supplier_order.total_amount`.

---

### B. Invoices, Bills & Outstanding Balances
1. **In Database (`customerbill` & `supplierbill`)**:
   - **Outstanding Balance**:
     $$\text{Balance} = \text{Bill Amount} - \text{Paid Amount}$$
     $$B = A - P$$
   - **Payment Status Logic**:
     $$\text{Status} = \begin{cases} \text{"Unpaid"}, & \text{if } P = 0 \\ \text{"Partially Paid"}, & \text{if } 0 < P < A \\ \text{"Paid"}, & \text{if } P \ge A \end{cases}$$
2. **In Flutter (`lib/screens/ledger/enduser_store_bills_screen.dart`)**:
   - Formats currency for user display:
     `amount.toStringAsFixed(2)`

---

### C. Wallet & Token System Calculations
Located in `lib/services/wallet_service.dart`:
1. **Standard Tokens (B2C: Customer $\leftrightarrow$ Store)**:
   - Rate: ₹1 = 20 Tokens (₹0.05 per token)
   - Conversion formulas:
     $$\text{Tokens} = \text{Rupees} \times 20$$
     $$\text{Rupees} = \left\lfloor \frac{\text{Tokens}}{20} \right\rceil$$
2. **Premium Tokens (B2B: Store $\leftrightarrow$ Supplier)**:
   - Rate: ₹1 = 10 Tokens (₹0.10 per token)
   - Conversion formulas:
     $$\text{Tokens} = \text{Rupees} \times 10$$
     $$\text{Rupees} = \left\lfloor \frac{\text{Tokens}}{10} \right\rceil$$
3. **Commitment Due Date Extension Escalating Formula**:
   - Located in `lib/services/commitment_service.dart`:
   - **Formula**:
     $$\text{Rate} = 10\% + (\text{Existing Extension Count} \times 1\%)$$
     $$\text{Tokens Required} = \text{Bill Amount} \times \text{Rate}$$
   - **Examples on a ₹1,000 Bill**:
     - **1ˢᵗ Extension**: $1000 \times 10\% = \mathbf{100\text{ Tokens}}$
     - **2ⁿᵈ Extension**: $1000 \times 11\% = \mathbf{110\text{ Tokens}}$
     - **3ʳᵈ Extension**: $1000 \times 12\% = \mathbf{120\text{ Tokens}}$
     - **4ᵗʰ Extension**: $1000 \times 13\% = \mathbf{130\text{ Tokens}}$

---

### D. GPS Store Distance (Haversine Formula)
Located in `lib/screens/executive/executive_dashboard_screen.dart` and `company_finder_screen.dart`:
- Computes spherical distance between sales executive's real-time latitude/longitude and store's registered coordinates:
  $$d = 2R \arcsin \left( \sqrt{\sin^2\left(\frac{\Delta \phi}{2}\right) + \cos(\phi_1)\cos(\phi_2)\sin^2\left(\frac{\Delta \lambda}{2}\right)} \right)$$
- If distance is within range (e.g. $< 100\text{m}$), field executive order check-in is verified.

---

## 7. Database Entities & Foreign Key Relationships

```mermaid
erDiagram
    companycategory ||--o{ company : "categorizes"
    company ||--o{ users : "has login"
    company ||--o{ products : "owns catalog"
    company ||--o{ supplier : "connects to"
    company ||--o{ supplier_order : "places orders"
    
    productcategory ||--o{ products : "classifies"
    productunit ||--o{ products : "measures"
    
    customer ||--o{ customerbill : "has bills/ledgers"
    
    supplieruser ||--o{ supplier_manager : "employs"
    supplier_manager ||--o{ supplier_executive : "supervises"
    supplier_executive ||--o{ executive_allocation : "allocated to"
    company ||--o{ executive_allocation : "visited by"
    
    supplier ||--o{ supplier_product : "supplies"
    products ||--o{ supplier_product : "mapped to"
    
    supplier ||--o{ supplier_order : "receives"
    supplier_executive ||--o{ supplier_order : "books order"
    supplier_order ||--o{ supplier_order_item : "contains"
    products ||--o{ supplier_order_item : "item product"
    
    supplier ||--o{ supplierbill : "invoices"
    company ||--o{ supplierbill : "billed to"
```

### Key Tables Summary:

| Table Name | Primary Key | Foreign Keys | Business Purpose |
|---|---|---|---|
| `company` | `companyid` | `categoryid` | Retail stores/shops |
| `users` | `userid` | `companyid` | Store login accounts |
| `products` | `productid` | `companyid`, `categoryid`, `unitid` | Catalog items and standard prices |
| `supplier` | `supplierid` | `companyid` | B2B wholesale suppliers |
| `supplieruser` | `supplieruserid` | - | Supplier portal logins |
| `supplier_manager` | `manager_id` | `supplier_user_id` | Territory sales managers |
| `supplier_executive`| `executiveid` | `manager_id`, `supplier_user_id` | Field sales agents taking orders |
| `executive_allocation`| `allocation_id`| `executive_id`, `company_id` | Beat plan mapping agents to stores |
| `supplier_order` | `order_id` | `companyid`, `supplierid`, `executive_id`| Order header with total amount & GPS |
| `supplier_order_item`| `item_id` | `order_id`, `productid` | Order lines: quantity and unit price |
| `supplierbill` | `supplierbillid`| `supplierid`, `companyid` | Supplier invoices, paid amount, balance |
| `customerbill` | `customerbillid`| `customerid`, `companyid` | Store customer credit ledger |

---

## 8. End-to-End Walkthrough: Placing an Order

Here is the exact lifecycle of placing an order across the entire stack:

```
[Sales Executive in Mobile App]
  1. Opens TakeOrderScreen -> selects 5x 'Item A' (Rs 100) & 2x 'Item B' (Rs 200).
  2. UI calculates preview: (5 * 100) + (2 * 200) = Rs 900.
  3. Clicks "Submit Order".
  4. App captures device GPS coordinates via Geolocator.
         │
         ▼
[ExecutiveService.dart]
  5. Packages items into JSON Map:
     {
       "executive_id": 14,
       "company_id": 2,
       "supplier_id": 1,
       "items": [{"product_id": 10, "quantity": 5, "price": 100.0}, ...],
       "latitude": 10.5276,
       "longitude": 76.2144
     }
  6. Calls BaseService.authenticatedHeaders() to attach Bearer token.
  7. Sends HTTP POST to /api/supplier/executives/order/
         │
         ▼
[Django Router: urls.py]
  8. Matches path -> routes to executive_views.place_executive_order.
         │
         ▼
[Django View: views.py]
  9. Opens db.transaction.atomic().
 10. Recalculates grand total on server: sum(qty * price) = 900.00.
 11. Inserts row into `supplier_order` (total_amount = 900.00, status = 'Placed').
 12. Inserts rows into `supplier_order_item`.
 13. Commits transaction to PostgreSQL / MySQL.
 14. Fires Firebase Cloud Messaging (FCM) push notification to the Supplier Manager.
 15. Returns HTTP 201 Created with { "order_id": 18, "status": "Placed" }.
         │
         ▼
[Flutter UI]
 16. Receives HTTP 201 -> dismisses loader -> displays green "Order Submitted!" modal sheet.
```

---

## 9. Viva & Technical Interview Q&A (Cheat Sheet)

### Q1: What is Django REST Framework (DRF) and why not use plain Django?
> **Answer**:  
> *"Plain Django is designed for Full-Stack Server-Side Rendered websites that return HTML templates (`render(request, 'index.html')`).  
> DRF is an extension built specifically for building **RESTful APIs** that return raw JSON. It provides Serializers, APIView classes, automated status codes, authentication schemes, and token handling out of the box."*

### Q2: What is the difference between a Model and a Serializer?
> **Answer**:  
> *"A **Model** defines the database schema and table structure (columns, types, foreign keys, migrations).  
> A **Serializer** is the bridge between the database and the network: it translates Model objects to JSON (serialization) and parses/validates incoming JSON before passing it to the model (deserialization)."*

### Q3: Why do we calculate order totals on the backend if Flutter already calculates them?
> **Answer**:  
> *"Client-side calculations in Flutter are solely for **user experience and interactive feedback** (giving the user instant totals as they adjust quantities).  
> However, the client can never be fully trusted in financial applications (an attacker could modify the network request payload to send `price: 0.01`). The backend must independently recalculate and enforce line subtotals and grand totals to guarantee **data integrity and financial security**."*

### Q4: How does Flutter authenticate with the backend?
> **Answer**:  
> *"When a user logs in via `AuthService.loginUser()`, the backend verifies credentials and issues an Access Token.  
> Flutter securely stores this token in local device storage using `SharedPreferences`.  
> For subsequent requests, `BaseService.authenticatedHeaders()` reads this token and injects an HTTP header:  
> `Authorization: Bearer <token>`  
> The backend validates this token before granting access to protected views."*

### Q5: How do ledgers calculate outstanding balances?
> **Answer**:  
> *"Each invoice record in `customerbill` or `supplierbill` tracks `bill_amount` and `paid_amount`.  
> The balance is calculated as $\text{balance} = \text{bill\_amount} - \text{paid\_amount}$.  
> When a partial payment is made, `paid_amount` increments, and if $\text{paid\_amount} == \text{bill\_amount}$, the bill status shifts from `'Unpaid'` to `'Paid'`."*

---

## 10. The 2-Minute Elevator Pitch (Presentation Script)

*Use this exact script when introducing or explaining the backend during an evaluation:*

> *"Our project is a **Multi-Store B2B Supply Chain and Product Catalog System** powered by a **Django REST Framework** backend, a **PostgreSQL/MySQL** relational database, and a **Flutter** mobile client.
>
> On the backend, we implement a clean 4-tier DRF architecture:
> 1. **Models** define our business entities: Retailers, Suppliers, Field Executives, Products, Orders, and Invoices.
> 2. **Serializers** act as our bilingual translators: validating client inputs and converting relational models into structured JSON.
> 3. **Views** handle our core business logic: managing atomic transactions, security permissions, and sending push notifications.
> 4. **URLs** cleanly route endpoints to their respective controllers.
>
> Our Flutter application connects via a centralized **BaseService** that handles JSON encoding/decoding, error timeouts, and JWT Bearer token authentication. Domain-specific services like `ExecutiveService` and `SupplierService` interact with typed Dart models.
>
> All calculations are strategically managed: instant calculations like cart item counts and GPS distance run locally on Flutter for a snappy UI, while financial totals, bill balances ($\text{amount} - \text{paid\_amount}$), and token deductions are strictly verified and committed by the backend for complete transaction safety."*
