# Chat Screen Modularization & Architecture Plan

## Executive Summary
* **Current State**: `lib/screens/chat/chat_screen.dart` is currently a monolithic file containing **8,092 lines** (~340 KB) handling network polling, audio recording/playback, media capture/preview, image grids, order status event timelines, bill generation sheets, coin deduction dialogs, message bubbles, swipe-to-reply, and a full-featured supplier order catalog.
* **Goal**: Modularize `chat_screen.dart` into cleanly isolated, single-responsibility files inside `lib/screens/chat/widgets/` and `lib/screens/chat/utils/`.
* **Strict Constraint**: **Zero UI / Layout / Shape Changes**. All visuals, paddings, border radii, colors, micro-animations, shadows, and behavioral logic remain **100% identical**.
* **Target Main File Size**: Reduce `chat_screen.dart` from 8,092 lines down to **~850 lines**.

---

## 1. Directory Structure

```text
lib/screens/chat/
├── chat_screen.dart                                # Main Screen Scaffold & Controller (~850 lines)
├── conversation_list_screen.dart                   # (Existing)
├── monitored_conversations_screen.dart             # (Existing)
├── order_requests_screen.dart                      # (Existing)
├── utils/
│   └── chat_date_utils.dart                        # Date separators, formatters, and timestamp string helpers
└── widgets/
    ├── typing_indicator.dart                       # 3-dot bouncing typing indicator animation
    ├── supplier_order_catalog_sheet.dart           # Supplier catalog browsing & ordering bottom sheet
    ├── full_screen_image_viewer.dart               # Pinch-to-zoom image viewer with save/share options
    ├── image_preview_modal.dart                    # Multi-image preview, captioning & camera picker sheet
    ├── send_bill_modal.dart                        # "Order Bill & Price" modal with tokens toggle & preset chips
    ├── chat_wallet_sheets.dart                     # Coin deduction, wallet status sheets & pre-confirm modals
    ├── chat_image_bubbles.dart                     # Standalone image bubbles & grouped grid image layouts
    ├── order_status_event_card.dart                # Order event timeline steps & tracking cards
    ├── bill_message_tile.dart                      # Bill message tile & countdown confirmation section
    ├── chat_message_input.dart                     # Message input bar, hold-to-record voice bar & reply banner
    └── chat_message_bubble.dart                    # Standard text/audio message bubble & context menus
```

---

## 2. Component Extraction Map & Specifications

### 2.1. `widgets/typing_indicator.dart` (~65 lines)
* **Extracted Classes**:
  * `_TypingDotsAnimation` $\to$ `TypingDotsAnimation`
  * `_TypingDotsAnimationState`
* **Inputs / Props**: Optional `Color? dotColor`.
* **Role**: Renders the 3 bouncing dots shown when the other party is typing.

---

### 2.2. `widgets/supplier_order_catalog_sheet.dart` (~730 lines)
* **Extracted Classes**:
  * `_SupplierOrderCatalogSheet` $\to$ `SupplierOrderCatalogSheet`
  * `_SupplierOrderCatalogSheetState`
* **Inputs / Props**:
  * `int supplierId`
  * `String supplierName`
  * `Function(String orderMessage) onOrderPlaced`
* **Role**: Self-contained product catalog bottom sheet with categories filter, search bar, item counter increment/decrement, and "Send Order" payload builder.

---

### 2.3. `widgets/full_screen_image_viewer.dart` (~185 lines)
* **Extracted Function / Widget**:
  * `FullScreenImageViewer` / `showFullScreenImageViewer(BuildContext, ...)`
* **Inputs / Props**:
  * `String imageUrl`
  * `String? localPath`
  * `String? caption`
  * `String? senderName`
  * `DateTime? timestamp`
* **Role**: InteractiveViewer with pinch-to-zoom, download to gallery, and native share sheet integration.

---

### 2.4. `widgets/image_preview_modal.dart` (~350 lines)
* **Extracted Function / Widget**:
  * `ImagePreviewModal` / `showImagePreviewModal(BuildContext, ...)`
* **Inputs / Props**:
  * `List<String> initialPaths`
  * `Function(List<String> paths, String? caption) onSendImages`
* **Role**: Full-screen modal with multi-image thumbnail carousel, caption input, image picker adder, and send button.

---

### 2.5. `widgets/send_bill_modal.dart` (~550 lines)
* **Extracted Function / Widget**:
  * `SendBillModal` / `showSendBillModal(BuildContext, ...)`
* **Inputs / Props**:
  * `dynamic orderMsg`
  * `Function({required String amount, required List<String> allItems, required Map<int, bool> itemAvailability, int? orderId, bool requireTokens}) onSendBill`
* **Role**: Modern Order Bill modal featuring preset chips, custom amount field, item stock toggles, and the "Require tokens to unlock" switch.

---

### 2.6. `widgets/chat_wallet_sheets.dart` (~640 lines)
* **Extracted Function / Widgets**:
  * `showSupplierWalletSheet(...)` (Coin deduction confirmation)
  * `showCompanyWalletSheet(...)` (Company coin status)
  * `showPreConfirmDialog(...)` (Summary modal with rules rows)
  * `showChatRechargeModal(...)` (Direct wallet top-up launcher)
* **Role**: All wallet, token deduction, and confirmation rule sheets displayed to both party types.

---

### 2.7. `widgets/order_status_event_card.dart` (~520 lines)
* **Extracted Widgets**:
  * `OrderStatusEventCard`
  * `StatusStepItem`
* **Inputs / Props**:
  * `dynamic msg`
  * `String text`
  * `VoidCallback? onScrollToBill`
* **Role**: Centered tracking card with vertical/horizontal step indicator showing order lifecycle changes (e.g. Order Placed $\to$ Bill Sent $\to$ Confirmed $\to$ Packed $\to$ Delivered).

---

### 2.8. `widgets/bill_message_tile.dart` (~800 lines)
* **Extracted Widgets**:
  * `BillMessageTile`
  * `BillConfirmationSection`
* **Inputs / Props**:
  * `dynamic msg`
  * `bool isMe`
  * `String userRole`
  * `VoidCallback onConfirm`
  * `VoidCallback onReject`
  * `VoidCallback onPack`
  * `VoidCallback onDeliver`
* **Role**: Renders bill details, items list, total amount, token lock badge, and the real-time countdown / action buttons.

---

### 2.9. `widgets/chat_image_bubbles.dart` (~520 lines)
* **Extracted Widgets**:
  * `ChatImageStandaloneBubble`
  * `ChatGroupedImagesBubble`
  * `ChatImageTile`
* **Role**: 1, 2, 3, or 4+ image collage grid bubbles with tap-to-view fullscreen integration and delete dialogs.

---

### 2.10. `widgets/chat_message_input.dart` (~600 lines)
* **Extracted Widgets**:
  * `ChatMessageInput`
  * `ReplyPreviewBar`
* **Inputs / Props**:
  * `TextEditingController textController`
  * `bool isRecording`
  * `int recordingDuration`
  * `List<double> recordedAmplitudes`
  * `dynamic replyingToMsg`
  * `VoidCallback onCancelReply`
  * `VoidCallback onStartRecord`
  * `VoidCallback onStopRecord`
  * `VoidCallback onCancelRecord`
  * `VoidCallback onAttachMedia`
  * `VoidCallback onOpenCatalog`
  * `VoidCallback onSendMessage`
* **Role**: Modern floating input container, hold-to-record voice audio banner, reply banner, and attachment button.

---

### 2.11. `widgets/chat_message_bubble.dart` (~750 lines)
* **Extracted Widgets**:
  * `ChatMessageBubble`
  * `ChatAudioBubble`
  * `QuotedReplyBox`
  * `SwipeToReplyWrapper`
  * `ChatTimeRow`
* **Role**: Core message bubble supporting text, audio player progress bar, quoted replies, swipe-to-reply gestures, delivery tick status, and long-press context menus.

---

### 2.12. `chat_screen.dart` (Orchestrator, ~850 lines)
* **Remaining Responsibilities**:
  * Scaffold, Custom App Bar (Avatar, Contact Info, Call Button, Action Overflow Menu).
  * State variables (message list, contact details, socket/polling status, scroll controller).
  * Data sync methods (`_loadMessages`, `_checkExecutiveUser`, `_fetchContactPhone`).
  * Scroll-to-bottom floating button and unread badge.
  * Clean assembly of `ListView.builder` delegating directly to the extracted widgets.

---

## 3. Step-by-Step Execution Plan

```mermaid
graph TD
    A[Phase 1: Utilities & Self-Contained Widgets] --> B[Phase 2: Modals & Dialog Sheets]
    B --> C[Phase 3: Message & Bill Bubbles]
    C --> D[Phase 4: Input Bar & Reply System]
    D --> E[Phase 5: Refactor ChatScreen & Verification]
```

### Phase 1: Utilities & Self-Contained Widgets
1. Create `utils/chat_date_utils.dart` for date/time formatting.
2. Extract `widgets/typing_indicator.dart` from lines 7297–7361.
3. Extract `widgets/supplier_order_catalog_sheet.dart` from lines 7362–8092.
4. Verify compilation with `flutter analyze`.

### Phase 2: Modals & Dialog Sheets
1. Extract `widgets/full_screen_image_viewer.dart`.
2. Extract `widgets/image_preview_modal.dart`.
3. Extract `widgets/send_bill_modal.dart`.
4. Extract `widgets/chat_wallet_sheets.dart`.
5. Verify compilation with `flutter analyze`.

### Phase 3: Message & Bill Bubbles
1. Extract `widgets/order_status_event_card.dart`.
2. Extract `widgets/bill_message_tile.dart`.
3. Extract `widgets/chat_image_bubbles.dart`.
4. Extract `widgets/chat_message_bubble.dart`.
5. Verify compilation with `flutter analyze`.

### Phase 4: Input Bar & Reply System
1. Extract `widgets/chat_message_input.dart`.
2. Wire up recording, media picking, and reply callbacks.
3. Verify compilation with `flutter analyze`.

### Phase 5: Refactor ChatScreen & Final Verification
1. Trim `chat_screen.dart` to import all newly created modular widgets.
2. Run full static analysis (`flutter analyze lib/screens/chat/`).
3. Verify hot reload in the running Chrome instance (`flutter run -d chrome`).
4. Confirm zero UI regressions and smooth interactive behavior.

---

## 4. Guarantees & Constraints Checklist
- [x] **No UI / CSS / Styling changes**: Every pixel, color code, radius, margin, and shadow is identical.
- [x] **No Breaking Logic**: Polling, sockets, audio recording, image uploads, and bill confirmations retain existing state logic.
- [x] **Incremental Safety**: Each phase is independently analyzed before moving to the next.
