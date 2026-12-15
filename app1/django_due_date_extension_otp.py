"""
=============================================================================
  On-Field Bill Due Date Extension — Django OTP Backend (Phase 2)
=============================================================================
  File:         django_due_date_extension_otp.py
  Purpose:      Zero-cost, secure app-to-app OTP authorization for on-field 
                bill due date extension using company store tokens.
  Integration:  Plug directly into your Django project (e.g. inside commitments
                or bills app) and include these routes in urls.py.
=============================================================================
"""

import os
import random
import logging
from datetime import datetime, timedelta
from django.db import models, transaction, connection
from django.utils import timezone
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework import status

# Import Firebase Admin & notification helper
try:
    from django_fcm_notifications import send_push_notification
except ImportError:
    try:
        import firebase_admin
        from firebase_admin import messaging

        def send_push_notification(fcm_token, title, body, data=None):
            if not fcm_token or str(fcm_token).strip() == '':
                return None
            try:
                data_payload = {k: str(v) for k, v in (data or {}).items()}
                message = messaging.Message(
                    notification=messaging.Notification(title=title, body=body),
                    data=data_payload,
                    android=messaging.AndroidConfig(
                        priority='high',
                        notification=messaging.AndroidNotification(
                            sound='notification_sound',
                            channel_id='custom_sound_channel_v2',
                            click_action='FLUTTER_NOTIFICATION_CLICK',
                        ),
                    ),
                    token=str(fcm_token).strip(),
                )
                return messaging.send(message)
            except Exception as e:
                logging.getLogger(__name__).error(f"[FCM] Failed to send: {e}")
                return None
    except Exception:
        def send_push_notification(fcm_token, title, body, data=None):
            logging.getLogger(__name__).warning(f"[FCM Placeholder] To: {fcm_token} | Title: {title} | Body: {body}")
            return None

logger = logging.getLogger(__name__)


# =============================================================================
# 1. RAW SQL SCHEMA / TABLE CREATION (Run this once on MySQL)
# =============================================================================
SQL_CREATE_TABLE = """
CREATE TABLE IF NOT EXISTS `due_date_extension_otp` (
  `id` int NOT NULL AUTO_INCREMENT,
  `company_id` int NOT NULL,
  `supplier_id` int NOT NULL,
  `bill_id` int NOT NULL,
  `bill_no` varchar(100) NOT NULL,
  `otp_code` varchar(6) NOT NULL,
  `new_due_date` date NOT NULL,
  `extension_days` int NOT NULL,
  `token_cost` int NOT NULL,
  `created_at` datetime(6) NOT NULL,
  `expires_at` datetime(6) NOT NULL,
  `is_used` tinyint(1) NOT NULL DEFAULT 0,
  PRIMARY KEY (`id`),
  KEY `idx_ext_otp_lookup` (`company_id`, `bill_id`, `is_used`, `otp_code`),
  CONSTRAINT `fk_ext_otp_company` FOREIGN KEY (`company_id`) REFERENCES `company` (`companyid`) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
"""


# =============================================================================
# 2. DJANGO MODEL DEFINITION
# =============================================================================
class DueDateExtensionOTP(models.Model):
    """
    Stores 4-digit temporary verification codes for on-field due date extensions.
    TTL is 5 minutes from generation.
    """
    company_id = models.IntegerField(db_index=True)
    supplier_id = models.IntegerField(db_index=True)
    bill_id = models.IntegerField(db_index=True)
    bill_no = models.CharField(max_length=100)
    otp_code = models.CharField(max_length=6)
    new_due_date = models.DateField()
    extension_days = models.IntegerField()
    token_cost = models.IntegerField(default=0)
    created_at = models.DateTimeField(auto_now_add=True)
    expires_at = models.DateTimeField()
    is_used = models.BooleanField(default=False)

    class Meta:
        db_table = 'due_date_extension_otp'
        managed = False  # Set to True if using Django migrations instead of raw SQL
        indexes = [
            models.Index(fields=['company_id', 'bill_id', 'is_used', 'otp_code']),
        ]

    def is_valid(self):
        """Returns True if the OTP has not been used and has not expired."""
        return not self.is_used and timezone.now() <= self.expires_at

    def __str__(self):
        return f"OTP {self.otp_code} for Bill #{self.bill_no} (Company: {self.company_id})"


# =============================================================================
# 3. HELPER FUNCTIONS
# =============================================================================
def generate_4_digit_otp() -> str:
    """Generate a cryptographically secure 4-digit PIN."""
    return f"{random.SystemRandom().randint(1000, 9999)}"


def get_company_fcm_tokens(company_id: int) -> list:
    """
    Fetches active FCM device tokens for the store owner / company users.
    Searches:
      1. users table where companyid = company_id
      2. company table where companyid = company_id (if fcm_token column exists)
      3. fcm_token table if present
    """
    tokens = []
    with connection.cursor() as cursor:
        # Check users table
        try:
            cursor.execute(
                "SELECT fcm_token FROM users WHERE companyid = %s AND fcm_token IS NOT NULL AND fcm_token != ''",
                [company_id]
            )
            for row in cursor.fetchall():
                if row[0]:
                    tokens.append(row[0].strip())
        except Exception:
            pass

        # Check company table (if token saved directly on company)
        try:
            cursor.execute(
                "SELECT fcm_token FROM company WHERE companyid = %s AND fcm_token IS NOT NULL AND fcm_token != ''",
                [company_id]
            )
            for row in cursor.fetchall():
                if row[0] and row[0].strip() not in tokens:
                    tokens.append(row[0].strip())
        except Exception:
            pass

        # Check enduser buyer table if linked to company
        try:
            cursor.execute(
                "SELECT fcm_token FROM enduser WHERE companyid = %s AND fcm_token IS NOT NULL AND fcm_token != ''",
                [company_id]
            )
            for row in cursor.fetchall():
                if row[0] and row[0].strip() not in tokens:
                    tokens.append(row[0].strip())
        except Exception:
            pass

    return list(set(tokens))


def get_bill_details(bill_id: int, bill_no: str = None) -> dict:
    """
    Retrieves current supplier bill information from `supplierbill` table.
    """
    with connection.cursor() as cursor:
        if bill_id and bill_id > 0:
            cursor.execute(
                """
                SELECT supplierbillid, supplierbillno, supplierbilldate, 
                       supplierbillamount, supplierbillduedate, paidamount, 
                       companyid, supplierid, balance
                FROM supplierbill 
                WHERE supplierbillid = %s
                """,
                [bill_id]
            )
        elif bill_no:
            cursor.execute(
                """
                SELECT supplierbillid, supplierbillno, supplierbilldate, 
                       supplierbillamount, supplierbillduedate, paidamount, 
                       companyid, supplierid, balance
                FROM supplierbill 
                WHERE supplierbillno = %s
                ORDER BY supplierbillid DESC LIMIT 1
                """,
                [bill_no]
            )
        else:
            return None

        row = cursor.fetchone()
        if not row:
            return None

        return {
            'supplierbillid': row[0],
            'supplierbillno': row[1],
            'supplierbilldate': row[2],
            'supplierbillamount': float(row[3]) if row[3] is not None else 0.0,
            'supplierbillduedate': row[4],
            'paidamount': float(row[5]) if row[5] is not None else 0.0,
            'companyid': row[6],
            'supplierid': row[7],
            'balance': float(row[8]) if row[8] is not None else 0.0,
        }


# =============================================================================
# 4. API ENDPOINT 1: REQUEST EXTENSION OTP
# =============================================================================
@api_view(['POST'])
@permission_classes([AllowAny])
def request_extension_otp(request):
    """
    Route: POST /api/commitments/request-extension-otp/
           POST /commitments/request-extension-otp/

    Triggered by Sales Executive on TakeOrderScreen when proposing a due date
    extension (+7d, +14d, etc.) to the Store Owner.

    Request Payload:
    {
        "company_id": 12,
        "supplier_id": 3,
        "bill_id": 1042,
        "bill_no": "BILL-1042",
        "new_due_date": "2026-10-14",
        "extension_days": 7,
        "token_cost": 100
    }

    Response:
    {
        "success": true,
        "message": "OTP sent to Store Owner app",
        "bill_id": 1042,
        "expires_in": 300
    }
    """
    data = request.data
    try:
        company_id = int(data.get('company_id', 0))
        supplier_id = int(data.get('supplier_id', 0))
        bill_id = int(data.get('bill_id', 0))
        bill_no = str(data.get('bill_no', '')).strip()
        new_due_date_str = str(data.get('new_due_date', '')).strip()
        extension_days = int(data.get('extension_days', 7))
        token_cost = int(data.get('token_cost', 0))
    except (ValueError, TypeError) as e:
        return Response({'success': False, 'error': f'Invalid parameter format: {e}'}, status=status.HTTP_400_BAD_REQUEST)

    if not company_id or not (bill_id or bill_no) or not new_due_date_str:
        return Response(
            {'success': False, 'error': 'company_id, bill_id (or bill_no), and new_due_date are required'},
            status=status.HTTP_400_BAD_REQUEST
        )

    # 1. Fetch & verify bill exists
    bill = get_bill_details(bill_id=bill_id, bill_no=bill_no)
    if not bill:
        return Response({'success': False, 'error': f'Bill #{bill_no or bill_id} not found in database'}, status=status.HTTP_404_NOT_FOUND)

    effective_bill_id = bill['supplierbillid']
    effective_bill_no = bill['supplierbillno']
    effective_company_id = bill['companyid'] or company_id
    effective_supplier_id = bill['supplierid'] or supplier_id

    # 2. Generate 4-digit OTP
    otp_code = generate_4_digit_otp()
    now = timezone.now()
    expires_at = now + timedelta(minutes=5)

    # 3. Invalidate any previous unconsumed OTPs for this bill
    with connection.cursor() as cursor:
        cursor.execute(
            """
            UPDATE due_date_extension_otp 
            SET is_used = 1 
            WHERE company_id = %s AND bill_id = %s AND is_used = 0
            """,
            [effective_company_id, effective_bill_id]
        )

        # Insert new OTP record
        cursor.execute(
            """
            INSERT INTO due_date_extension_otp 
            (company_id, supplier_id, bill_id, bill_no, otp_code, new_due_date, extension_days, token_cost, created_at, expires_at, is_used)
            VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, 0)
            """,
            [
                effective_company_id,
                effective_supplier_id,
                effective_bill_id,
                effective_bill_no,
                otp_code,
                new_due_date_str,
                extension_days,
                token_cost,
                now,
                expires_at,
            ]
        )

    logger.info(f"[Extension OTP] Created OTP {otp_code} for Bill #{effective_bill_no} (Company: {effective_company_id}, Cost: {token_cost} tokens)")

    # 4. Dispatch Push Notification (FCM) to the Store Owner's mobile device
    store_tokens = get_company_fcm_tokens(effective_company_id)
    sent_count = 0

    notif_title = "🔔 Due Date Extension Request"
    notif_body = (
        f"Sales Executive is requesting +{extension_days} days for Bill #{effective_bill_no}. "
        f"Fee: {token_cost} Tokens.\n"
        f"Your Approval OTP is: {otp_code}"
    )
    notif_data = {
        'type': 'due_extension_otp',
        'otp': otp_code,
        'bill_id': str(effective_bill_id),
        'bill_no': str(effective_bill_no),
        'extension_days': str(extension_days),
        'new_due_date': str(new_due_date_str),
        'token_cost': str(token_cost),
        'expires_in': '300',
    }

    for token in store_tokens:
        res = send_push_notification(
            fcm_token=token,
            title=notif_title,
            body=notif_body,
            data=notif_data
        )
        if res:
            sent_count += 1

    return Response({
        'success': True,
        'message': 'OTP sent to Store Owner app via push notification',
        'bill_id': effective_bill_id,
        'bill_no': effective_bill_no,
        'devices_notified': sent_count,
        'expires_in': 300,
        # For development / debugging convenience if store is on test emulator:
        'dev_otp': otp_code if os.environ.get('DEBUG', 'False') == 'True' else None,
    }, status=status.HTTP_200_OK)


# =============================================================================
# 5. API ENDPOINT 2: VERIFY AND EXTEND
# =============================================================================
@api_view(['POST'])
@permission_classes([AllowAny])
def verify_and_extend(request):
    """
    Route: POST /api/commitments/verify-and-extend/
           POST /commitments/verify-and-extend/

    Triggered when the Sales Executive types the 4-digit OTP told to them by
    the Store Owner and taps "Confirm & Extend".

    Request Payload:
    {
        "company_id": 12,
        "supplier_id": 3,
        "bill_id": 1042,
        "bill_no": "BILL-1042",
        "otp_code": "4829",
        "new_due_date": "2026-10-14",
        "extension_days": 7,
        "token_cost": 100,
        "executive_id": 5
    }

    Response:
    {
        "success": true,
        "message": "Due date extended successfully",
        "bill_id": 1042,
        "new_due_date": "2026-10-14",
        "token_cost": 100
    }
    """
    data = request.data
    try:
        company_id = int(data.get('company_id', 0))
        supplier_id = int(data.get('supplier_id', 0))
        bill_id = int(data.get('bill_id', 0))
        bill_no = str(data.get('bill_no', '')).strip()
        otp_code = str(data.get('otp_code', '')).strip()
        new_due_date_str = str(data.get('new_due_date', '')).strip()
        extension_days = int(data.get('extension_days', 7))
        token_cost = int(data.get('token_cost', 0))
        executive_id = data.get('executive_id')
    except (ValueError, TypeError) as e:
        return Response({'success': False, 'error': f'Invalid parameter format: {e}'}, status=status.HTTP_400_BAD_REQUEST)

    if not company_id or not (bill_id or bill_no) or not otp_code or not new_due_date_str:
        return Response(
            {'success': False, 'error': 'company_id, bill_id, otp_code, and new_due_date are required'},
            status=status.HTTP_400_BAD_REQUEST
        )

    # 1. Fetch Bill
    bill = get_bill_details(bill_id=bill_id, bill_no=bill_no)
    if not bill:
        return Response({'success': False, 'error': f'Bill #{bill_no or bill_id} not found in database'}, status=status.HTTP_404_NOT_FOUND)

    effective_bill_id = bill['supplierbillid']
    effective_bill_no = bill['supplierbillno']
    effective_company_id = bill['companyid'] or company_id
    effective_supplier_id = bill['supplierid'] or supplier_id
    previous_due_date = str(bill['supplierbillduedate'] or bill['supplierbilldate'] or '')

    now = timezone.now()

    # 2. Verify OTP in database
    with connection.cursor() as cursor:
        cursor.execute(
            """
            SELECT id, otp_code, expires_at, is_used, token_cost, extension_days, new_due_date
            FROM due_date_extension_otp
            WHERE company_id = %s AND bill_id = %s AND otp_code = %s
            ORDER BY id DESC LIMIT 1
            """,
            [effective_company_id, effective_bill_id, otp_code]
        )
        row = cursor.fetchone()

        if not row:
            return Response({'success': False, 'error': 'Invalid OTP entered. Please verify with the Store Owner.'}, status=status.HTTP_400_BAD_REQUEST)

        otp_id = row[0]
        expires_at = row[2]
        is_used = bool(row[3])
        recorded_cost = row[4] or token_cost

        if is_used:
            return Response({'success': False, 'error': 'This OTP has already been used.'}, status=status.HTTP_400_BAD_REQUEST)

        # Make aware if expires_at is naive
        if timezone.is_naive(expires_at):
            expires_at = timezone.make_aware(expires_at, timezone.get_current_timezone())

        if now > expires_at:
            return Response({'success': False, 'error': 'This OTP has expired (5 min limit). Please request a new code.'}, status=status.HTTP_400_BAD_REQUEST)

        # 3. ATOMIC TRANSACTION: Extend Due Date & Mark OTP Consumed
        try:
            with transaction.atomic():
                # A. Mark OTP used
                cursor.execute(
                    "UPDATE due_date_extension_otp SET is_used = 1 WHERE id = %s",
                    [otp_id]
                )

                # B. Update Bill Due Date in supplierbill
                cursor.execute(
                    """
                    UPDATE supplierbill 
                    SET supplierbillduedate = %s 
                    WHERE supplierbillid = %s
                    """,
                    [new_due_date_str, effective_bill_id]
                )

                # C. Record history in commitment table
                narration = f"Extended by +{extension_days} days via Field Executive #{executive_id or 'Field'} (Fee: {recorded_cost} tokens)"
                cursor.execute(
                    """
                    INSERT INTO commitment 
                    (bill_no, supplierbillid, company_id, supplier_id, previous_due_date, new_due_date, bill_due_date, extension_days, narration, created_at, updated_at)
                    VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
                    """,
                    [
                        effective_bill_no,
                        effective_bill_id,
                        effective_company_id,
                        effective_supplier_id,
                        previous_due_date,
                        new_due_date_str,
                        new_due_date_str,
                        extension_days,
                        narration,
                        now,
                        now,
                    ]
                )

                # D. Token Deduction if wallet table exists
                try:
                    cursor.execute(
                        """
                        UPDATE company 
                        SET token_balance = GREATEST(0, token_balance - %s) 
                        WHERE companyid = %s
                        """,
                        [recorded_cost, effective_company_id]
                    )
                except Exception:
                    # If token_balance column does not exist on company, pass silently
                    pass

        except Exception as e:
            logger.error(f"[Extension Transaction Error]: {e}", exc_info=True)
            return Response({'success': False, 'error': f'Failed to commit due date update: {e}'}, status=status.HTTP_500_INTERNAL_SERVER_ERROR)

    logger.info(f"[Extension Confirmed] Bill #{effective_bill_no} extended to {new_due_date_str}. {recorded_cost} tokens applied.")

    # 4. Dispatch Confirmation Notification to Store Owner
    store_tokens = get_company_fcm_tokens(effective_company_id)
    confirm_title = "✅ Due Date Extended Successfully"
    confirm_body = (
        f"Bill #{effective_bill_no} has been extended to {new_due_date_str}. "
        f"{recorded_cost} tokens were transferred to supplier."
    )
    for token in store_tokens:
        send_push_notification(
            fcm_token=token,
            title=confirm_title,
            body=confirm_body,
            data={
                'type': 'due_extension_success',
                'bill_id': str(effective_bill_id),
                'bill_no': str(effective_bill_no),
                'new_due_date': str(new_due_date_str),
                'token_cost': str(recorded_cost),
            }
        )

    return Response({
        'success': True,
        'message': f'Due date successfully extended to {new_due_date_str}',
        'bill_id': effective_bill_id,
        'bill_no': effective_bill_no,
        'previous_due_date': previous_due_date,
        'new_due_date': new_due_date_str,
        'extension_days': extension_days,
        'token_cost': recorded_cost,
    }, status=status.HTTP_200_OK)


# =============================================================================
# 6. URL ROUTING CONFIGURATION
# =============================================================================
"""
To integrate into your Django project urls.py, add:

from django.urls import path
from .django_due_date_extension_otp import request_extension_otp, verify_and_extend

urlpatterns = [
    # ... existing routes ...
    path('api/commitments/request-extension-otp/', request_extension_otp, name='request_extension_otp'),
    path('api/commitments/verify-and-extend/', verify_and_extend, name='verify_and_extend'),
    
    # Also support without /api prefix if BaseService routes directly:
    path('commitments/request-extension-otp/', request_extension_otp),
    path('commitments/verify-and-extend/', verify_and_extend),
]
"""
