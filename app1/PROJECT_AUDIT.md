# Project Data-Flow and Risk Audit

**Review date:** 2026-09-30  
**Status:** Findings only; no application or backend code was changed. Second-pass review performed against the current working trees.

## Scope

Reviewed the Flutter screen inventory and navigation references across all 48 screen files, then traced wallet, commitment, product-supplier, chat/order, and authentication flows into Django. Backend source reviewed from `D:/app001/product_catalog_api`. Both repositories had existing uncommitted changes during the second pass; those changes were preserved and findings below describe the current source. This is a source-level review, not a complete line-by-line audit of every API endpoint or a live device/production penetration test.

## Findings

### Critical: API mutations do not enforce authenticated ownership

The backend's DRF settings do not define a restrictive default permission policy, and the wallet/order handlers are `@api_view` endpoints without per-view permission classes. The Flutter requests also do not carry an authorization token. In this configuration, API callers can access wallet and order operations by guessing or obtaining IDs, including wallet recharge/deduction and order confirmation/delivery/forfeiture. Similar risks likely apply to other endpoints; review every API route, not only wallet routes.

**Evidence:** `catalog_project/settings.py` (`REST_FRAMEWORK`); `products/views/chat_views.py` (`get_enduser_wallet`, `confirm_order_bill`, `complete_order_delivery`, `company_pack_order`, `forfeit_order_coins`, wallet handlers); Flutter `lib/services/wallet_service.dart` and `lib/services/chat_service.dart` send no auth header.

**Action:** Implement authentication and enforce role/record-level authorization on every read and write. Do not trust IDs supplied in URL/body as proof of ownership.

### Critical: Credentials are stored as plain text

Company, end-user, supplier, manager, and executive passwords are stored in ordinary model fields and compared directly during login. A database or backup exposure would reveal usable passwords, including passwords reused elsewhere.

**Evidence:** `products/views/auth_views.py` (`register_user`, `login_user`, `register_enduser`, `login_enduser`, `login_supplier`); `products/views/manager_views.py` (`register_supplier_manager`, `login_supplier_manager`); password fields in `products/models.py`.

**Action:** Migrate to Django's password hashers (or an equivalent established authentication system), reset existing credentials, and issue authenticated sessions/tokens after login. Never return or log raw passwords.

### Critical: Client-side wallet state can create free or inconsistent coins

`WalletService.getBalance` supplies a local default of 1,000 and chooses the higher of cached and server balances. `recharge` writes the new balance locally before the backend call and returns `success: true` when the request fails. `deductCoins` ignores the HTTP status/body and returns success after a local deduction even if the server rejected it. The UI can therefore report successful wallet mutations that the backend did not commit; later reads may restore a stale higher balance.

**Evidence:** `lib/services/wallet_service.dart` (`getBalance`, `recharge`, `deductCoins`).

**Action:** Treat the backend as the sole balance authority. Do not fabricate success or use a default balance for an authenticated account. Check response status and business result, and refresh from the server after a successful mutation. If offline operation is required, use a server-backed idempotent sync/outbox design, not client-created credits.

### Critical: Order confirmation accepts client-selected coin amount and may skip the debit

The Flutter client sends `required_coins`; `confirm_order_bill` accepts that value instead of deriving the amount from trusted order data. The handler also continues confirmation when no end-user can be resolved, which means no balance debit is made. This can undercharge or confirm an order without locking coins.

**Evidence:** `lib/services/chat_service.dart` (`confirmOrderBill`); `products/views/chat_views.py` (`confirm_order_bill`).

**Action:** Derive the amount from persisted order data on the server, require the authenticated customer and related order, and reject confirmation if the debit and order-state update cannot commit together.

### High: Order settlement does not enforce valid state transitions

The delivery handler can mark a message delivered and refund its lock without requiring that it is in an eligible state. The forfeiture handler does not verify that the pickup deadline has expired or that the order is in the expected packing state before applying the penalty. The message row is locked transactionally, which helps prevent duplicate concurrent settlement, but it does not enforce these business preconditions.

**Evidence:** `products/views/chat_views.py` (`complete_order_delivery`, `company_pack_order`, `forfeit_order_coins`).

**Action:** Define allowed state transitions and validate the current state, actor, and deadline server-side before changing balances or status. Add idempotency and replay tests for concurrent calls.

### High: Supplier wallet balance is not backed by a declared database field

Supplier wallet handlers use `getattr(..., 'coins_balance', ...)` and assign `target.coins_balance`, but neither `Supplieruser` nor `Supplier` declares a `coins_balance` model field. Django model `save()` persists concrete fields, not arbitrary Python attributes, so supplier top-ups/deductions are not reliably persisted. The read path then falls back to 1,000.

**Evidence:** `products/models.py` (`Supplieruser`, `Supplier`); `products/views/chat_views.py` (`get_supplier_wallet`, `recharge_supplier_wallet`, `deduct_supplier_wallet`).

**Action:** Add and migrate a real balance field or, preferably, a wallet/ledger model. Use one unambiguous supplier identity consistently; the current endpoints accept either supplier-user IDs or supplier IDs, which can resolve to different accounts.

### High: Commitment can be saved without a successful coin charge

The commitment UI saves the due-date extension first, then calls `deductCoins`. It does not check the returned `success` value. Separately, `CommitmentService.saveCommitment` fabricates a local commitment and returns it when all backend requests fail, so the UI can show success even though no server record exists.

**Evidence:** `lib/screens/commitments/commitments_screen.dart` (`_saveCommitment`); `lib/services/commitment_service.dart` (`saveCommitment`); `lib/services/wallet_service.dart` (`deductCoins`).

**Action:** Move the commitment and debit into one authorized backend transaction. Return an error if the server fails; do not present local-only persistence as a successful server save. If offline drafts are a requirement, label them as pending and reconcile explicitly.

### High, conditional: Recharge endpoint mints arbitrary amounts without payment verification

The recharge handlers increment the requested balance based on an arbitrary client-supplied `amount`; there is no payment-provider verification or idempotency key in these flows. If Frontlly Coins represent paid value, this enables free credits and duplicate credits on retries. If coins are intentionally free/demo-only, document that and keep the endpoint non-production.

**Evidence:** `products/views/chat_views.py` (`recharge_enduser_wallet`, `recharge_company_wallet`, `recharge_supplier_wallet`); `lib/services/wallet_service.dart` (`recharge`).

**Action:** For paid credits, grant only from verified payment-provider events, with server-side amount/product validation and idempotent event processing.

### High: Production security settings have unsafe defaults

Django defaults `DEBUG` to true, has a hard-coded insecure fallback `SECRET_KEY`, allows every host, and enables all CORS origins. `render.yaml` does not set `DEBUG` or `SECRET_KEY`. The app may be safer if the deployed environment overrides these values, but that was not verified.

**Evidence:** `catalog_project/settings.py`; `render.yaml`.

**Action:** Fail closed in production: require a strong environment-provided secret, set `DEBUG=False`, restrict `ALLOWED_HOSTS` and CORS origins, and validate deployment configuration. Do not rely on local development defaults in production.

### Medium: Wallet transaction history is incomplete and inconsistent

End-user operations create `CoinTransaction` records, but company/supplier recharge and deduction handlers do not create a server-side ledger. Flutter `getTransactions` reads only local preferences; local entries are capped at 50 and may not match server state. This makes reconciliation and investigation difficult.

**Evidence:** `products/models.py` (`CoinTransaction` is end-user-only); `products/views/chat_views.py` (company/supplier wallet mutation handlers); `lib/services/wallet_service.dart` (`getTransactions`, `_recordTransaction`).

**Action:** Use an append-only server-side ledger for every role, recording actor, amount, reason, reference, idempotency key, and timestamp. Treat local history as cache only.

### Medium: End-user deduction route is missing

`WalletService.deductCoins` constructs `/enduser/wallet/<id>/deduct/` for the end-user role, but `products/urls.py` exposes no matching route or backend handler. If this role uses the generic deduction method, the API returns 404; the client currently ignores that response and still reports a successful local deduction. No current screen call site for end-user `deductCoins` was found, so this is a latent API-contract defect rather than a confirmed active screen path.

**Evidence:** `lib/services/wallet_service.dart` (`deductCoins`); `products/urls.py` (end-user wallet routes).

**Action:** Either implement the authorized server-side endpoint with a persisted ledger, or reject end-user deductions in the client/API instead of silently falling back to local state.

### Medium: Supplier product category and unit metadata are blank

`get_supplier_products` reads category and unit attributes as `categoryname` and `unitname`, but the Django models define them as `productcategoryname` and `productunitname`. The response therefore sends empty `category_name` and `unit` values. Executive order-taking and chat product views consume `category_name`, so category labels/grouping are missing even though products and prices can load.

**Evidence:** `products/models.py` (`Productcategory`, `Productunit`); `products/views/supplier_product_views.py` (`get_supplier_products`); `lib/screens/executive/take_order_screen.dart`; `lib/screens/chat/chat_screen.dart`.

**Action:** Read the declared model fields (or serialize them) and add a response-contract test covering category, unit, product price, and supplier price.

### Low: Get-started screen is not in the production startup flow

The logged-out startup in `lib/main.dart` selects `LoginScreen`; `GetStartedScreen` has no reference from production Dart code. The existing widget test manually injects `GetStartedScreen`, so it does not verify the app's real startup route. This is only a product issue if the get-started screen is intended to be shown before login.

**Evidence:** `lib/main.dart`; `lib/screens/auth/get_started_screen.dart`; `test/widget_test.dart`.

**Action:** Confirm the intended logged-out landing screen, then either wire it into startup or update/remove the stale expectation.

### Medium: Backend test suite currently fails to import

`manage.py test products --keepdb` fails before running tests because `products/tests.py` imports `_build_financial_summary` from `products.views`, but that symbol is not exported there. No wallet-specific tests were found in the reviewed test file.

**Evidence:** `products/tests.py`; `products/views/__init__.py`.

**Action:** Fix the import/export or import the helper from its owning module, then add backend tests for wallet authorization, insufficient balance, retries, concurrent debits, duplicate refunds, and order state/deadline rules.

### Low: Service-account key is tracked in the Flutter repository

`serviceAccountKey.json` is tracked in the private Flutter repository and is not excluded by that repository's `.gitignore`. A private repo reduces public exposure but still shares the file with collaborators and every clone. The credential contents were not opened or validated during this review.

**Action:** Keep server credentials out of client repositories, restrict access, and rotate/revoke the key if it was ever exposed outside intended access. The backend repository has ignore rules for service-account key filenames; its tracked status was not checked.

## Verification

- `python manage.py check`: passed with no Django system-check issues. It warned that `DATABASE_URL` was unset, so this does not validate the deployed database connection.
- `python manage.py test products --keepdb`: failed during test import due to the missing helper export; tests did not run.
- Flutter `flutter test`: failed one supplier-allocation widget test. The test searches for an `ElevatedButton` and expects no shadow, while the current screen uses a `Container`/`InkWell` with a shadow; three other tests passed. This appears to be a stale test expectation, but the intended button design should be confirmed.
- Flutter `flutter analyze --no-pub`: reported 120 warning/info diagnostics, primarily lint and deprecation findings; no analyzer errors were reported.
- API route comparison confirmed that the end-user wallet deduction client path has no matching Django URL. The supplier category/unit response mismatch was confirmed against both models and consuming screens.
- No live API calls, production deployment settings, payment provider, or database transaction behavior were verified.
