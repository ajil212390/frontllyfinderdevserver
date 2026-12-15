"""
Django FCM Notifications Helper Module
======================================
Ready-to-use functions for:
1. 💬 Chat Messages
2. 🛍️ New Orders
3. 🔄 Order Status Changes
4. 🧾 Bills / Invoices
5. 🔑 Token Sync API View
"""

import os
import firebase_admin
from firebase_admin import credentials, messaging
from rest_framework.decorators import api_view
from rest_framework.response import Response

# ── 1. INITIALIZATION ──────────────────────────────────────────────────────────
KEY_PATH = os.path.join(os.path.dirname(__file__), 'serviceAccountKey.json')

if not firebase_admin._apps:
    try:
        cred = credentials.Certificate(KEY_PATH)
        firebase_admin.initialize_app(cred)
        print("[FCM] Firebase Admin successfully initialized.")
    except Exception as e:
        print(f"[FCM] Warning: Failed to initialize Firebase Admin with {KEY_PATH}: {e}")

# ── 2. CORE SEND HELPER ────────────────────────────────────────────────────────
def send_push_notification(fcm_token, title, body, data=None):
    """
    Sends a push notification to a device token using Firebase Cloud Messaging (V1).
    """
    if not fcm_token or str(fcm_token).strip() == '':
        return None

    try:
        data_payload = {k: str(v) for k, v in (data or {}).items()}
        
        message = messaging.Message(
            notification=messaging.Notification(
                title=title,
                body=body,
            ),
            data=data_payload,
            android=messaging.AndroidConfig(
                priority='high',
                notification=messaging.AndroidNotification(
                    sound='notification_sound', # Match the raw resource name in Flutter
                    channel_id='custom_sound_channel_v2', # Match Flutter channel ID
                    click_action='FLUTTER_NOTIFICATION_CLICK',
                ),
            ),
            token=str(fcm_token).strip(),
        )
        response = messaging.send(message)
        print(f"[FCM] Notification sent successfully: {response}")
        return response
    except Exception as e:
        print(f"[FCM] Failed to send notification: {e}")
        return None

# ── 3. SPECIFIC NOTIFICATION TRIGGERS ──────────────────────────────────────────

def send_chat_message_notification(recipient_fcm_token, sender_name, message_text, conversation_id=0):
    """
    1. 💬 Triggered when a new chat message is sent.
    """
    preview = message_text.strip()
    if preview.startswith('[reply:'):
        # Strip reply tags for the notification preview
        parts = preview.split('\n', 1)
        if len(parts) > 1:
            preview = parts[1].strip()
    if len(preview) > 80:
        preview = preview[:77] + '...'

    return send_push_notification(
        fcm_token=recipient_fcm_token,
        title=f"💬 {sender_name}",
        body=preview if preview else "Sent you an attachment",
        data={
            'type': 'chat',
            'conversation_id': str(conversation_id),
            'sender_name': str(sender_name),
        }
    )

def send_new_order_notification(seller_fcm_token, buyer_name, product_name, quantity, order_id=0):
    """
    2. 🛍️ Triggered when a new order is placed in chat or store.
    """
    return send_push_notification(
        fcm_token=seller_fcm_token,
        title="🛍️ New Order Placed!",
        body=f"{buyer_name} ordered {quantity}x {product_name}",
        data={
            'type': 'order',
            'order_id': str(order_id),
            'buyer_name': str(buyer_name),
            'product_name': str(product_name),
        }
    )

def send_order_status_notification(buyer_fcm_token, product_name, status, order_id=0):
    """
    3. 🔄 Triggered when order status changes (accepted, declined, cancelled).
    """
    status_str = str(status).lower()
    if status_str == 'accepted':
        title = "Order Accepted!"
        body = f"Your order for '{product_name}' was accepted."
    elif status_str == 'declined':
        title = "Order Declined"
        body = f"Your order for '{product_name}' was declined."
    elif status_str == 'cancelled':
        title = "Order Cancelled"
        body = f"The order for '{product_name}' was cancelled."
    else:
        title = f"Order {status.capitalize()}"
        body = f"Status updated for '{product_name}': {status}"

    return send_push_notification(
        fcm_token=buyer_fcm_token,
        title=title,
        body=body,
        data={
            'type': 'order_status',
            'order_id': str(order_id),
            'status': status_str,
            'product_name': str(product_name),
        }
    )

def send_bill_notification(buyer_fcm_token, company_name, amount, order_id=0):
    """
    4. 🧾 Triggered when a company accepts an order and sends a bill/amount.
    """
    return send_push_notification(
        fcm_token=buyer_fcm_token,
        title="🧾 Order Accepted & Bill Sent",
        body=f"{company_name} accepted your order & sent bill ({amount}). Lock with tokens to confirm pickup.",
        data={
            'type': 'bill',
            'order_id': str(order_id),
            'amount': str(amount),
            'company_name': str(company_name),
        }
    )

# ── 4. DJANGO REST VIEW FOR TOKEN UPDATES ─────────────────────────────────────
@api_view(['POST'])
def update_fcm_token(request):
    """
    Endpoint: POST /api/update-fcm-token/
    Payload: { "fcm_token": "...", "user_id": 1, "user_type": "enduser" }
    """
    token = request.data.get('fcm_token')
    user_id = request.data.get('user_id')
    user_type = request.data.get('user_type')

    if not token or not user_id:
        return Response({'error': 'fcm_token and user_id are required'}, status=400)

    # Note: Replace or adapt these queries to match your exact Django models:
    # try:
    #     if user_type == 'enduser':
    #         EndUser.objects.filter(id=user_id).update(fcm_token=token)
    #     elif user_type == 'company':
    #         CompanyUser.objects.filter(id=user_id).update(fcm_token=token)
    #     elif user_type == 'supplier':
    #         Supplier.objects.filter(id=user_id).update(fcm_token=token)
    #     elif user_type == 'executive':
    #         SupplierExecutive.objects.filter(id=user_id).update(fcm_token=token)
    #     elif user_type == 'manager':
    #         SupplierManager.objects.filter(id=user_id).update(fcm_token=token)
    # except Exception as e:
    #     return Response({'error': str(e)}, status=500)

    return Response({'status': 'success', 'message': f'FCM token registered for {user_type} #{user_id}'})
