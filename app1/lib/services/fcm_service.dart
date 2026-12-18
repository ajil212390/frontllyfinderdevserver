import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:audioplayers/audioplayers.dart';
import 'base_service.dart';
import 'chat_service.dart';
import 'commitment_service.dart';
import '../firebase_options.dart';
import '../screens/chat/chat_screen.dart';

@pragma('vm:entry-point')
void _notificationTapBackground(NotificationResponse notificationResponse) {
  if (notificationResponse.payload != null && notificationResponse.payload!.isNotEmpty) {
    SharedPreferences.getInstance().then((prefs) {
      prefs.setString('pending_notification_payload', notificationResponse.payload!);
    });
  }
}

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    // FIX #7: Guard against duplicate init (isolate may already have Firebase running)
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform, // explicit options, no native guessing
      );
    }

    // FIX #8 (Flutter side): Backend now sends data-only messages.
    // We always build and show a local notification from the data payload.
    // The old gate (message.notification == null) is kept as a safety fallback
    // but will always be true now that the backend sends data-only.
    if (message.notification == null) {
      String title = FcmService._deriveNotificationTitle(message.data);
      String body = FcmService._deriveNotificationBody(message.data);

      final lowerTitle = title.toLowerCase();
      if (title.isEmpty ||
          lowerTitle == 'notification' ||
          lowerTitle == 'new notification' ||
          lowerTitle == 'text message' ||
          lowerTitle == 'text_message') {
        title = 'New Message';
      }

      final lowerBody = body.toLowerCase();
      if (body.isEmpty ||
          lowerBody == 'tap to open chat' ||
          lowerBody == 'text message' ||
          lowerBody == 'text_message') {
        body = 'You have a new message.';
      }

      final int convId = int.tryParse(message.data['conversation_id']?.toString() ?? '0') ?? 0;
      final int notifId = convId > 0
          ? (20000 + convId)
          : (DateTime.now().millisecondsSinceEpoch % 100000);

      final FlutterLocalNotificationsPlugin localNotif = FlutterLocalNotificationsPlugin();

      const AndroidInitializationSettings androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
      const InitializationSettings initSettings = InitializationSettings(android: androidSettings);
      await localNotif.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          if (response.payload != null && response.payload!.isNotEmpty) {
            _notificationTapBackground(response);
          }
        },
        onDidReceiveBackgroundNotificationResponse: _notificationTapBackground,
      );

      final bigTextStyle = BigTextStyleInformation(
        body,
        contentTitle: title,
        htmlFormatBigText: false,
        htmlFormatContentTitle: false,
      );

      final androidPlugin = localNotif
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          'custom_sound_channel_v2',
          'High Importance Notifications',
          description: 'This channel is used for important notifications like messages, voice notes, orders, and bills.',
          importance: Importance.max,
          playSound: true,
          sound: RawResourceAndroidNotificationSound('notification_sound'),
          enableVibration: true,
        ),
      );

      await localNotif.show(
        notifId,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            'custom_sound_channel_v2', // Matches FcmService._channel.id
            'High Importance Notifications',
            channelDescription: 'This channel is used for important notifications like messages, voice notes, orders, and bills.',
            importance: Importance.max,
            priority: Priority.max,
            fullScreenIntent: true,
            visibility: NotificationVisibility.public,
            category: AndroidNotificationCategory.message,
            playSound: true,
            sound: const RawResourceAndroidNotificationSound('notification_sound'),
            enableVibration: true,
            styleInformation: bigTextStyle,
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
            sound: 'notification_sound.mp3',
          ),
        ),
        payload: jsonEncode(message.data),
      );
    }
  } catch (e) {
    debugPrint('Background handler error: $e');
  }
}

class FcmService {
  static final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;
  static final FlutterLocalNotificationsPlugin _localNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'custom_sound_channel_v2',
    'High Importance Notifications',
    description: 'This channel is used for important notifications like messages, voice notes, orders, and bills.',
    importance: Importance.max,
    playSound: true,
    sound: RawResourceAndroidNotificationSound('notification_sound'),
    enableVibration: true,
  );
  static final AudioPlayer _notifAudioPlayer = AudioPlayer();
  static int _lastSoundPlayedTimestamp = 0;
  static final Map<String, int> _recentNotificationKeys = {};

  static bool _isDuplicateNotification(int convId, String title, String body) {
    final now = DateTime.now().millisecondsSinceEpoch;
    _recentNotificationKeys.removeWhere((_, time) => now - time > 4000);
    final key = '${convId}_${title.trim()}_${body.trim()}';
    if (_recentNotificationKeys.containsKey(key)) {
      return true;
    }
    _recentNotificationKeys[key] = now;
    return false;
  }

  static GlobalKey<NavigatorState>? navigatorKey;
  static int? currentActiveConversationId;
  static Timer? _messagePollingTimer;
  static final Map<String, String> _knownFingerprints = {};
  static final Map<String, String> _knownUpdatedAt = {}; // track last updatedAt per conversation
  static bool _hasInitializedWatcher = false;
  static int? _lastShownOtpId;
  static final ValueNotifier<Map<String, dynamic>?> pendingOtpNotifier = ValueNotifier<Map<String, dynamic>?>(null);

  static Future<void> initialize({GlobalKey<NavigatorState>? navKey}) async {
    navigatorKey = navKey;
    startMessageWatcher();

    try {
      if (kIsWeb) {
        // Web runs message watcher & in-app banner overlay
        return;
      }

      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform, // explicit options
      );

      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

      // Request notification permissions
      NotificationSettings settings = await _firebaseMessaging.requestPermission(
        alert: true,
        announcement: false,
        badge: true,
        carPlay: false,
        criticalAlert: false,
        provisional: false,
        sound: true,
      );

      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        debugPrint('User declined notification permission');
      }

      // Initialize Flutter Local Notifications for heads-up alerts
      const AndroidInitializationSettings initializationSettingsAndroid =
          AndroidInitializationSettings('@mipmap/ic_launcher');

      const DarwinInitializationSettings initializationSettingsDarwin =
          DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );

      const InitializationSettings initializationSettings = InitializationSettings(
        android: initializationSettingsAndroid,
        iOS: initializationSettingsDarwin,
      );

      await _localNotificationsPlugin.initialize(
        initializationSettings,
        onDidReceiveNotificationResponse: (NotificationResponse response) {
          if (response.payload != null && response.payload!.isNotEmpty) {
            _handleNotificationPayload(response.payload!);
          }
        },
        onDidReceiveBackgroundNotificationResponse: _notificationTapBackground,
      );

      // 1. Check if launched directly from a local notification (app was terminated)
      try {
        final launchDetails = await _localNotificationsPlugin.getNotificationAppLaunchDetails();
        if (launchDetails != null && launchDetails.didNotificationLaunchApp) {
          final payload = launchDetails.notificationResponse?.payload;
          if (payload != null && payload.isNotEmpty) {
            WidgetsBinding.instance.addPostFrameCallback((_) async {
              await Future.delayed(const Duration(milliseconds: 600));
              _handleNotificationPayload(payload);
            });
          }
        }
      } catch (e) {
        debugPrint('Error checking local notification launch details: $e');
      }

      // 2. Check pending payload saved in SharedPreferences
      try {
        final prefs = await SharedPreferences.getInstance();
        final pendingPayload = prefs.getString('pending_notification_payload');
        if (pendingPayload != null && pendingPayload.isNotEmpty) {
          await prefs.remove('pending_notification_payload');
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            await Future.delayed(const Duration(milliseconds: 600));
            _handleNotificationPayload(pendingPayload);
          });
        }
      } catch (_) {}

      // Create Android Notification Channel
      final androidPlugin = _localNotificationsPlugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.createNotificationChannel(_channel);
      await androidPlugin?.requestNotificationsPermission();

      // Set foreground presentation
      await FirebaseMessaging.instance.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      // Listen for foreground FCM messages
      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        _showForegroundNotification(message);
      });

      // Handle notification opened when app was in background
      FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
        _handleNotificationData(message.data);
      });

      // 3. Check if app was opened directly from FCM terminated state notification
      RemoteMessage? initialMessage = await _firebaseMessaging.getInitialMessage();
      if (initialMessage != null) {
        final data = initialMessage.data;
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          await Future.delayed(const Duration(milliseconds: 600));
          _handleNotificationData(data);
        });
      }

      // Retrieve FCM device token
      final token = await _firebaseMessaging.getToken();
      if (token != null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('fcm_token', token);
        debugPrint('FCM Token retrieved: $token');
        await syncFcmToken();
      }

      // Listen to token refreshes
      _firebaseMessaging.onTokenRefresh.listen((newToken) async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('fcm_token', newToken);
        await syncFcmToken();
      });

    } catch (e) {
      debugPrint('FCM Initialization error: $e');
    }
  }

  /// Public method to check and process any pending notification tap payload on resume
  static Future<void> checkPendingNotification() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final pendingPayload = prefs.getString('pending_notification_payload');
      if (pendingPayload != null && pendingPayload.isNotEmpty) {
        await prefs.remove('pending_notification_payload');
        _handleNotificationPayload(pendingPayload);
      }
    } catch (_) {}
  }

  /// Derives notification title from payload type (Sender Name on top)
  static String _deriveNotificationTitle(Map<String, dynamic> data) {
    String senderName = (data['sender_name'] ??
            data['title_name'] ??
            data['company_name'] ??
            data['user_name'] ??
            data['enduser_name'] ??
            '')
        .toString()
        .trim();

    final lowerSender = senderName.toLowerCase();
    if (lowerSender == 'text message' ||
        lowerSender == 'text_message' ||
        lowerSender == 'notification' ||
        lowerSender == 'new notification' ||
        lowerSender == 'new message') {
      senderName = '';
    }

    if (senderName.isNotEmpty) {
      return senderName;
    }

    final String type = (data['type'] ?? data['notification_type'] ?? '').toString().toLowerCase();
    if (type == 'due_extension_otp') {
      return '⚡ Approval OTP';
    } else if (type == 'due_extension_success' || type == 'due_extension_supplier_credited') {
      return '📅 Due Date Extended';
    } else if (type == 'executive_order') {
      return '📋 New Field Order';
    } else if (type == 'voice' || data['is_voice'] == 'true' || data['is_voice'] == true || data.containsKey('audio_url')) {
      return '🎙️ Voice Message';
    } else if (type == 'image' || data['has_image'] == true) {
      return '📷 Photo';
    } else if (type == 'invoice' || type == 'bill' || data['is_bill'] == 'true' || data['is_bill'] == true) {
      return '🧾 Order Accepted & Bill Sent';
    } else if (type == 'order' || type == 'new_order' || type == 'order_placed') {
      return '🛍️ New Order';
    } else if (type == 'order_locked') {
      return '🔒 Order Locked';
    } else if (type == 'order_packed') {
      return '📦 Order Packed & Ready';
    } else if (type == 'order_picked_up' || type == 'order_delivered' || type == 'order_completed') {
      return '✅ Order Picked Up';
    } else if (type == 'token_credit' || type == 'wallet_credit') {
      return '🪙 Tokens Credited';
    } else if (type == 'token_debit' || type == 'wallet_debit') {
      return '💳 Tokens Debited';
    }
    return '💬 New Message';
  }

  /// Derives notification body from payload type (Message content below title)
  static String _deriveNotificationBody(Map<String, dynamic> data) {
    final String type = (data['type'] ?? data['notification_type'] ?? '').toString().toLowerCase();
    String text = (data['text'] ?? data['text_content'] ?? data['message'] ?? data['body'] ?? '').toString().trim();
    final lowerText = text.toLowerCase();
    if (lowerText == 'text message' || lowerText == 'text_message') {
      text = '';
    }
    final String amount = (data['amount'] ?? data['bill_amount'] ?? data['total_amount'] ?? data['price'] ?? '').toString().trim().replaceAll('₹', '').trim();

    if (type == 'due_extension_otp') {
      final otp = (data['otp'] ?? '').toString();
      final bill = (data['bill_no'] ?? data['bill_id'] ?? '').toString();
      final days = (data['extension_days'] ?? '7').toString();
      return '⚡ OTP: $otp for Bill #$bill (+$days Days)\nTap to view code.';
    } else if (type == 'due_extension_success') {
      final bill = (data['bill_no'] ?? data['bill_id'] ?? '').toString();
      final date = (data['new_due_date'] ?? '').toString();
      return '✅ Bill #$bill extended to $date successfully.';
    } else if (type == 'due_extension_supplier_credited') {
      final bill = (data['bill_no'] ?? data['bill_id'] ?? '').toString();
      final date = (data['new_due_date'] ?? '').toString();
      final days = (data['extension_days'] ?? '7').toString();
      final tokens = (data['token_cost'] ?? '0').toString();
      final compName = (data['company_name'] ?? 'Company').toString();
      return '🪙 $compName extended Bill #$bill to $date (+$days Days). +$tokens Premium Tokens credited.';
    } else if (type == 'executive_order') {
      final execName = (data['executive_name'] ?? 'Executive').toString();
      final orderId = (data['order_id'] ?? '').toString();
      return '📋 Executive $execName placed Order #$orderId.\nTap to view details.';
    }

    if (type == 'order' || type == 'new_order' || type == 'order_placed' || text.contains('New Order') || text.contains('🛍')) {
      if (amount.isNotEmpty) {
        return '🛍️ Placed a new order (Total: $amount Tokens)\nTap to view details.';
      }
      return '🛍️ Placed a new order\nTap to view details.';
    }

    if (type == 'voice' || data['is_voice'] == 'true' || data['is_voice'] == true || data.containsKey('audio_url')) {
      final duration = data['duration']?.toString();
      return (duration != null && duration.isNotEmpty)
          ? '🎙️ Voice message (${duration}s)'
          : '🎙️ Voice message';
    } else if (type == 'image' || data['has_image'] == true) {
      return '📷 Photo';
    } else if (type == 'invoice' || type == 'bill' || data['is_bill'] == 'true' || data['is_bill'] == true || text.contains('Order Bill') || text.contains('🧾')) {
      if (amount.isNotEmpty) {
        return '🧾 Order Accepted & Bill Sent: $amount Tokens\nLock with tokens to confirm pickup.';
      }
      return '🧾 Order Accepted & Bill Amount Sent\nLock with tokens to confirm pickup.';
    } else if (type == 'order_accepted' || data['order_status'] == 'accepted') {
      return '🧾 Order Accepted & Bill Amount Sent\nTap to view and lock tokens.';
    } else if (type == 'order_locked') {
      final coins = (data['coins_locked'] ?? '').toString();
      if (coins.isNotEmpty && coins != '0') {
        return '🔒 Order Locked ($coins Tokens)\nCustomer confirmed pickup guarantee.';
      }
      return '🔒 Order Locked\nCustomer confirmed pickup guarantee.';
    } else if (type == 'order_packed') {
      return '📦 Order Packed & Ready for Pickup\nPlease collect within 6 hours.';
    } else if (type == 'order_picked_up' || type == 'order_delivered' || type == 'order_completed') {
      final coins = (data['coins_refunded'] ?? '').toString();
      if (coins.isNotEmpty && coins != '0') {
        return '✅ Order Picked Up Successfully\n$coins Tokens refunded to your wallet.';
      }
      return '✅ Order Picked Up Successfully\nThank you for shopping!';
    } else if (type == 'token_credit' || type == 'wallet_credit') {
      final tokens = (data['tokens'] ?? data['amount'] ?? '').toString();
      final balance = (data['balance'] ?? '').toString();
      final reason = (data['reason'] ?? '').toString();
      if (balance.isNotEmpty && balance != '0') {
        return '🪙 +$tokens Tokens credited to your wallet (Balance: $balance).';
      } else if (reason.isNotEmpty) {
        return '🪙 +$tokens Tokens credited: $reason.';
      }
      return '🪙 +$tokens Tokens credited to your wallet.';
    } else if (type == 'token_debit' || type == 'wallet_debit') {
      final tokens = (data['tokens'] ?? data['amount'] ?? '').toString();
      final balance = (data['balance'] ?? '').toString();
      final reason = (data['reason'] ?? '').toString();
      if (balance.isNotEmpty && balance != '0') {
        return '💳 $tokens Tokens debited from your wallet (Balance: $balance).';
      } else if (reason.isNotEmpty) {
        return '💳 $tokens Tokens debited: $reason.';
      }
      return '💳 $tokens Tokens debited from your wallet.';
    } else if (type == 'order_declined' || data['order_status'] == 'declined') {
      return '❌ Declined your order';
    } else if (type == 'order_cancelled' || data['order_status'] == 'cancelled') {
      return '⚠️ Order was cancelled';
    } else if (text.isNotEmpty) {
      return _cleanNotificationText(text);
    }
    return '💬 Tap to open chat';
  }

  static String _cleanNotificationText(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty ||
        trimmed.toLowerCase() == 'text message' ||
        trimmed.toLowerCase() == 'text_message') {
      return '💬 New message';
    }
    // If the text does not already start with an icon/emoji, add a neat message icon
    if (!trimmed.startsWith(RegExp(r'[\u{1F300}-\u{1F9FF}\u{2600}-\u{26FF}\u{2700}-\u{27BF}]', unicode: true))) {
      return '💬 $trimmed';
    }
    return trimmed;
  }

  /// Show system notification when foreground notification arrives
  static void _showForegroundNotification(RemoteMessage message) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String lastAccountType = prefs.getString('lastAccountType') ?? '';
      final String type = (message.data['type'] ?? message.data['notification_type'] ?? '').toString().toLowerCase();
      final String text = (message.data['text'] ?? message.data['text_content'] ?? message.data['message'] ?? message.data['body'] ?? '').toString();

      // End user should never receive "New order" notifications for their own placed orders
      if (lastAccountType == 'enduser' && (type == 'order' || type == 'new_order' || text.contains('New Order') || text.contains('🛍️'))) {
        return;
      }

      final int conversationId = int.tryParse(message.data['conversation_id']?.toString() ?? '0') ?? 0;
      // If user is currently looking at this conversation, do not show duplicate notification popup
      if (conversationId > 0 && conversationId == currentActiveConversationId) {
        return;
      }

      // 1. Sender name ON TOP (Title)
      String title = _deriveNotificationTitle(message.data);
      if (title.isEmpty || title.toLowerCase() == 'notification' || title.toLowerCase() == 'text message') {
        title = lastAccountType == 'company' ? 'Customer' : 'Store';
      }

      // 2. Message content BELOW (Body)
      String body = _deriveNotificationBody(message.data);
      if (body.isEmpty || body.toLowerCase() == 'text message') {
        body = 'Tap to open chat';
      }

      // 3. Deduplicate: Prevent double notification if FCM and watcher both fire
      if (_isDuplicateNotification(conversationId, title, body)) {
        return;
      }

      // Seed watcher fingerprint so background watcher doesn't duplicate this notification
      if (conversationId > 0) {
        _knownFingerprints['cid_$conversationId'] = 'fcm_${title}_$body';
      }

      // Fix D: message.notification is null (data-only) — never call .hashCode on it
      final int notifId = conversationId > 0
          ? (20000 + conversationId)
          : (DateTime.now().millisecondsSinceEpoch % 100000);

      showNotification(
        id: notifId,
        title: title,
        body: body,
        data: message.data,
      );

      // If on-field Due Date Extension OTP arrives while Store Owner is inside the app,
      // pop up the approval modal dialog immediately:
      if (type == 'due_extension_otp') {
        final otp = (message.data['otp'] ?? '').toString();
        final billNo = (message.data['bill_no'] ?? message.data['bill_id'] ?? '').toString();
        final extensionDays = (message.data['extension_days'] ?? '7').toString();
        final tokenCost = (message.data['token_cost'] ?? '0').toString();
        final newDueDate = (message.data['new_due_date'] ?? '').toString();
        final ctx = navigatorKey?.currentContext;
        if (ctx != null && otp.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            showDueDateOtpDialog(
              ctx,
              otp: otp,
              billNo: billNo,
              extensionDays: extensionDays,
              tokenCost: tokenCost,
              newDueDate: newDueDate,
            );
          });
        }
      }
    } catch (_) {}
  }

  /// Public helper to trigger system notification
  static Future<void> showNotification({
    int? id,
    required String title,
    required String body,
    Map<String, dynamic>? data,
    String? subText,
  }) async {
    try {
      HapticFeedback.mediumImpact();
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - _lastSoundPlayedTimestamp > 1200) {
        _lastSoundPlayedTimestamp = now;
        try {
          _notifAudioPlayer.play(AssetSource('notification_sound.mp3'));
        } catch (_) {}
      }

      if (!kIsWeb) {
        final int convId = int.tryParse(data?['conversation_id']?.toString() ?? '0') ?? 0;
        final notifId = id ?? (convId > 0 ? (20000 + convId) : (DateTime.now().millisecondsSinceEpoch % 100000));
        final bigTextStyle = BigTextStyleInformation(
          body,
          contentTitle: title,
          summaryText: subText,
          htmlFormatBigText: false,
          htmlFormatContentTitle: false,
        );

        await _localNotificationsPlugin.show(
          notifId,
          title,
          body,
          NotificationDetails(
            android: AndroidNotificationDetails(
              _channel.id,
              _channel.name,
              channelDescription: _channel.description,
              importance: Importance.max,
              priority: Priority.max,
              fullScreenIntent: true,
              visibility: NotificationVisibility.public,
              category: AndroidNotificationCategory.message,
              playSound: true,
              sound: const RawResourceAndroidNotificationSound('notification_sound'),
              enableVibration: true,
              styleInformation: bigTextStyle,
              subText: subText,
            ),
            iOS: const DarwinNotificationDetails(
              presentAlert: true,
              presentBadge: true,
              presentSound: true,
              sound: 'notification_sound.mp3',
            ),
          ),
          payload: data != null ? jsonEncode(data) : null,
        );
      } else {
        // Web in-app floating banner with direct Open action
        final ctx = navigatorKey?.currentContext;
        if (ctx != null) {
          ScaffoldMessenger.of(ctx).hideCurrentSnackBar();
          ScaffoldMessenger.of(ctx).showSnackBar(
            SnackBar(
              elevation: 4,
              backgroundColor: const Color(0xFF0F172A),
              behavior: SnackBarBehavior.floating,
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              content: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: const BoxDecoration(
                      color: Color(0xFF0284C7),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.chat_bubble_rounded, color: Colors.white, size: 16),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 13.5),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          body,
                          style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              duration: const Duration(seconds: 4),
              action: SnackBarAction(
                label: 'OPEN',
                textColor: const Color(0xFF38BDF8),
                onPressed: () {
                  if (data != null) _handleNotificationData(data);
                },
              ),
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Error showing notification: $e');
    }
  }

  /// Handle click navigation when user taps notification
  static void _handleNotificationPayload(String payloadStr) {
    try {
      final Map<String, dynamic> data = jsonDecode(payloadStr);
      _handleNotificationData(data);
    } catch (_) {}
  }

  /// Route to appropriate screen upon notification click
  static Future<void> _handleNotificationData(Map<String, dynamic> data) async {
    debugPrint('Notification clicked with data: $data');

    // Wait for navigator to be available and mounted (up to 6 seconds)
    int attempts = 0;
    while ((navigatorKey == null || navigatorKey?.currentState == null) && attempts < 30) {
      await Future.delayed(const Duration(milliseconds: 200));
      attempts++;
    }

    final navState = navigatorKey?.currentState;
    if (navState == null || !navState.mounted) {
      debugPrint('Navigator state is still not available after waiting, skipping navigation');
      return;
    }

    // Ensure the current frame has finished building before navigating
    try {
      await WidgetsBinding.instance.endOfFrame;
    } catch (_) {}

    try {
      final prefs = await SharedPreferences.getInstance();
      String lastAccountType = prefs.getString('lastAccountType') ?? '';
      if (lastAccountType.isEmpty) {
        if (prefs.getBool('isCompanyLoggedIn') == true || prefs.getBool('isLoggedIn') == true) {
          lastAccountType = 'company';
        } else if (prefs.getBool('isExecutiveLoggedIn') == true) {
          lastAccountType = 'executive';
        } else if (prefs.getBool('isEndUserLoggedIn') == true) {
          lastAccountType = 'enduser';
        } else if (prefs.getBool('isSupplierLoggedIn') == true) {
          lastAccountType = 'supplier';
        } else if (prefs.getBool('isManagerLoggedIn') == true) {
          lastAccountType = 'manager';
        }
      }

      final int currentCompanyId = prefs.getInt('loggedInUserId') ?? prefs.getInt('userId') ?? prefs.getInt('companyId') ?? 0;
      final int currentEndUserId = prefs.getInt('endUserId') ?? prefs.getInt('userId') ?? prefs.getInt('enduserid') ?? 0;
      final int currentExecutiveId = prefs.getInt('executiveId') ?? 0;

      final String type = (data['type'] ?? data['notification_type'] ?? '').toString().toLowerCase();

      // If user tapped on Due Date Extension OTP notification:
      if (type == 'due_extension_otp') {
        if (!navState.mounted) return;
        final otp = (data['otp'] ?? '').toString();
        final billNo = (data['bill_no'] ?? data['bill_id'] ?? '').toString();
        final extensionDays = (data['extension_days'] ?? '7').toString();
        final tokenCost = (data['token_cost'] ?? '0').toString();
        final newDueDate = (data['new_due_date'] ?? '').toString();
        navState.popUntil((route) => route.isFirst);
        showDueDateOtpDialog(
          navState.context,
          otp: otp,
          billNo: billNo,
          extensionDays: extensionDays,
          tokenCost: tokenCost,
          newDueDate: newDueDate,
        );
        return;
      }

      // Comprehensive list of all chat-related notification events:
      // text messages, voice messages, photos, order placed, order locked, order packed,
      // order picked up/delivered, order accepted, order declined, order cancelled, bills & invoices.
      const Set<String> chatNotificationTypes = {
        'chat',
        'text',
        'message',
        'voice',
        'audio',
        'image',
        'photo',
        'order',
        'new_order',
        'order_placed',
        'order_accepted',
        'order_declined',
        'order_cancelled',
        'order_locked',
        'order_packed',
        'order_picked_up',
        'order_delivered',
        'order_completed',
        'order_status',
        'bill',
        'invoice',
      };

      final int parsedConversationId = int.tryParse(data['conversation_id']?.toString() ?? '0') ?? 0;
      final bool isExplicitChatType = chatNotificationTypes.contains(type) ||
          data['is_bill'] == 'true' ||
          data['is_bill'] == true ||
          data['is_voice'] == 'true' ||
          data['is_voice'] == true ||
          data['has_image'] == 'true' ||
          data['has_image'] == true;

      // Token transactions, wallet alerts, due extensions are non-chat notifications
      final bool isNonChatType = type.startsWith('token_') ||
          type.startsWith('wallet_') ||
          type.startsWith('due_extension_') ||
          type == 'general' ||
          type == 'announcement' ||
          type == 'reminder' ||
          type == 'orders' ||
          type == 'order_history';

      final bool isChatNotification = (isExplicitChatType || parsedConversationId > 0) && !isNonChatType;

      if (!isChatNotification) {
        // NON-CHAT NOTIFICATION (token transactions, wallet updates, due date success, etc.):
        // As requested by the user, tapping should simply bring/keep the app open on the home dashboard.
        debugPrint('Non-chat notification tapped ($type) -> Popping to home screen');
        navState.popUntil((route) => route.isFirst);
        return;
      }

      // CHAT NOTIFICATION -> Navigate directly to ChatScreen
      int conversationId = parsedConversationId;
      int companyId = int.tryParse(data['company_id']?.toString() ?? data['companyid']?.toString() ?? '0') ?? 0;
      int? enduserId = int.tryParse(data['enduser_id']?.toString() ?? data['endsuerid']?.toString() ?? data['enduserid']?.toString() ?? '');
      int? executiveId = int.tryParse(data['executive_id']?.toString() ?? data['executiveid']?.toString() ?? data['effective_user_id']?.toString() ?? '');
      int? supplierId = int.tryParse(data['supplier_id']?.toString() ?? data['supplierid']?.toString() ?? '');
      int? supplierUserId = int.tryParse(data['supplier_user_id']?.toString() ?? data['supplieruserid']?.toString() ?? '');
      String conversationType = (data['conversation_type'] ?? '').toString().trim().toLowerCase();
      String connectionStatus = (data['connection_status'] ?? '').toString().trim().toLowerCase();
      String titleName = (data['title_name'] ??
          data['sender_name'] ??
          data['company_name'] ??
          data['user_name'] ??
          data['enduser_name'] ??
          '').toString().trim();

      // Clean generic placeholders from titleName
      final lowerTitle = titleName.toLowerCase();
      if (lowerTitle == 'text message' ||
          lowerTitle == 'notification' ||
          lowerTitle == 'new notification') {
        titleName = '';
      }

      // If conversationId is known, enrich missing details from backend
      if (conversationId > 0 && (companyId == 0 || (enduserId == null && executiveId == null && supplierId == null) || titleName.isEmpty || conversationType.isEmpty)) {
        try {
          final details = await ChatService.getConversationDetails(conversationId: conversationId);
          if (details != null) {
            final int fetchedComp = int.tryParse(details['company_id']?.toString() ?? details['companyid']?.toString() ?? '0') ?? 0;
            if (fetchedComp > 0) companyId = fetchedComp;

            final int? fetchedEu = int.tryParse(details['enduser_id']?.toString() ?? details['endsuerid']?.toString() ?? details['enduserid']?.toString() ?? '');
            if (fetchedEu != null && fetchedEu > 0) enduserId = fetchedEu;

            final int? fetchedEx = int.tryParse(details['executive_id']?.toString() ?? details['executiveid']?.toString() ?? details['effective_user_id']?.toString() ?? '');
            if (fetchedEx != null && fetchedEx > 0) executiveId = fetchedEx;

            final int? fetchedSup = int.tryParse(details['supplier_id']?.toString() ?? details['supplierid']?.toString() ?? '');
            if (fetchedSup != null && fetchedSup > 0) supplierId = fetchedSup;

            final int? fetchedSu = int.tryParse(details['supplier_user_id']?.toString() ?? details['supplieruserid']?.toString() ?? '');
            if (fetchedSu != null && fetchedSu > 0) supplierUserId = fetchedSu;

            final String fetchedType = (details['conversation_type'] ?? '').toString().trim().toLowerCase();
            if (fetchedType.isNotEmpty) conversationType = fetchedType;

            final String fetchedConn = (details['connection_status'] ?? '').toString().trim().toLowerCase();
            if (fetchedConn.isNotEmpty) connectionStatus = fetchedConn;

            if (titleName.isEmpty) {
              if (lastAccountType == 'company') {
                final candidates = [
                  details['executive_name'],
                  details['supplier_name'],
                  details['enduser_name'],
                  details['sender_name'],
                ];
                for (final c in candidates) {
                  final s = (c ?? '').toString().trim();
                  if (s.isNotEmpty) {
                    titleName = s;
                    break;
                  }
                }
              } else {
                titleName = (details['company_name'] ?? details['store_name'] ?? '').toString().trim();
              }
            }
          }
        } catch (e) {
          debugPrint('Error enriching conversation details: $e');
        }
      }

      // If conversationId is still 0, lookup from conversations list using available IDs
      if (conversationId == 0) {
        try {
          final targetCompId = companyId > 0 ? companyId : currentCompanyId;
          if (lastAccountType == 'enduser') {
            final eu = enduserId ?? currentEndUserId;
            if (eu > 0) {
              final convs = await ChatService.getEndUserConversations(eu);
              for (final c in convs) {
                if (c['company_id']?.toString() == targetCompId.toString() ||
                    c['companyid']?.toString() == targetCompId.toString()) {
                  conversationId = int.tryParse(c['conversation_id']?.toString() ?? c['id']?.toString() ?? '0') ?? 0;
                  if (titleName.isEmpty) {
                    titleName = (c['company_name'] ?? c['companyname'] ?? '').toString().trim();
                  }
                  break;
                }
              }
            }
          } else if (lastAccountType == 'company' && targetCompId > 0) {
            if (enduserId != null && enduserId > 0) {
              final convs = await ChatService.getCompanyConversations(targetCompId);
              for (final c in convs) {
                if (c['enduser_id']?.toString() == enduserId.toString() ||
                    c['enduserid']?.toString() == enduserId.toString()) {
                  conversationId = int.tryParse(c['conversation_id']?.toString() ?? c['id']?.toString() ?? '0') ?? 0;
                  if (titleName.isEmpty) {
                    titleName = (c['enduser_name'] ?? c['customer_name'] ?? '').toString().trim();
                  }
                  break;
                }
              }
            } else if (executiveId != null && executiveId > 0) {
              final convs = await ChatService.getCompanyExecutiveConversations(targetCompId);
              for (final c in convs) {
                if (c['executive_id']?.toString() == executiveId.toString() ||
                    c['executiveid']?.toString() == executiveId.toString()) {
                  conversationId = int.tryParse(c['conversation_id']?.toString() ?? c['id']?.toString() ?? '0') ?? 0;
                  if (titleName.isEmpty) {
                    titleName = (c['executive_name'] ?? '').toString().trim();
                  }
                  break;
                }
              }
            }
          } else if (lastAccountType == 'executive') {
            final ex = executiveId ?? currentExecutiveId;
            if (ex > 0) {
              final convs = await ChatService.getExecutiveConversations(ex);
              for (final c in convs) {
                if (c['company_id']?.toString() == targetCompId.toString() ||
                    c['companyid']?.toString() == targetCompId.toString()) {
                  conversationId = int.tryParse(c['conversation_id']?.toString() ?? c['id']?.toString() ?? '0') ?? 0;
                  if (titleName.isEmpty) {
                    titleName = (c['company_name'] ?? c['companyname'] ?? '').toString().trim();
                  }
                  break;
                }
              }
            }
          }
        } catch (e) {
          debugPrint('Error finding conversation for chat notification: $e');
        }
      }

      // Default role fallback IDs
      if (companyId == 0 && lastAccountType == 'company') {
        companyId = currentCompanyId;
      }
      if ((enduserId == null || enduserId == 0) && lastAccountType == 'enduser') {
        enduserId = currentEndUserId;
      }
      if ((executiveId == null || executiveId == 0) && lastAccountType == 'executive') {
        executiveId = currentExecutiveId;
      }

      if (titleName.isEmpty) {
        titleName = lastAccountType == 'company' ? 'Customer' : 'Store';
      }

      // If user is already looking at this exact conversation, do not push duplicate
      if (conversationId > 0 && conversationId == currentActiveConversationId) {
        debugPrint('User is already viewing conversation $conversationId');
        return;
      }

      final String senderType = lastAccountType.isNotEmpty ? lastAccountType : 'enduser';

      final bool isDirectSupplier = conversationType == 'supplier' ||
          (supplierId != null && supplierId > 0) ||
          (supplierUserId != null && supplierUserId > 0) ||
          lastAccountType == 'supplier';

      // Always pop to root and push ChatScreen directly for all chat notifications
      navState.popUntil((route) => route.isFirst);
      navState.push(
        MaterialPageRoute(
          builder: (context) => ChatScreen(
            conversationId: conversationId,
            companyId: companyId,
            enduserId: enduserId,
            executiveId: executiveId,
            supplierId: supplierId,
            supplierUserId: supplierUserId,
            titleName: titleName,
            senderType: senderType,
            isDirectSupplierConv: isDirectSupplier,
            initialConnectionStatus: connectionStatus.isNotEmpty ? connectionStatus : null,
          ),
        ),
      );
      return;
    } catch (e) {
      debugPrint('Error navigating from notification: $e');
    }
  }

  /// Displays a modal popup to the Store Owner with the 4-digit approval OTP
  /// requested on-field by the sales executive.
  /// Displays a modern, premium modal popup to the Store Owner with the 4-digit approval OTP
  /// requested on-field by the sales executive.
  static void showDueDateOtpDialog(
    BuildContext context, {
    required String otp,
    required String billNo,
    required String extensionDays,
    required String tokenCost,
    required String newDueDate,
  }) {
    final digits = otp.trim().split('');
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        backgroundColor: Colors.white,
        elevation: 12,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Top Amber Decorative Banner
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Color(0xFFFEF3C7), Color(0xFFFDE68A)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFF59E0B), Color(0xFFD97706)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFD97706).withValues(alpha: 0.35),
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: const Icon(Icons.shield_rounded, color: Colors.white, size: 36),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Approval Code',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF92400E),
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Due Date Extension Request',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFB45309),
                      ),
                    ),
                  ],
                ),
              ),

              // Content Details
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Bill Info Details Chip
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Bill Number', style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
                              Text('#$billNo', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF0F172A))),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Extension', style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
                              Text('+$extensionDays Days ($newDueDate)', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF0284C7))),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Token Fee', style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B), fontWeight: FontWeight.w500)),
                              Text('$tokenCost Premium Tokens', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: Color(0xFFD97706))),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    // 4-Digit Code Blocks
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFFDE68A), width: 1.5),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: digits.map((digit) {
                          return Container(
                            width: 54,
                            height: 62,
                            margin: const EdgeInsets.symmetric(horizontal: 5),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: const Color(0xFFF59E0B), width: 2),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFF59E0B).withValues(alpha: 0.2),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Text(
                              digit,
                              style: const TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF92400E),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Security Instruction
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.lock_rounded, size: 15, color: Color(0xFFD97706)),
                        const SizedBox(width: 6),
                        const Text(
                          'Read this 4-digit code to the Field Executive',
                          style: TextStyle(fontSize: 12.5, color: Color(0xFF92400E), fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Actions Row: Copy Code & Done Button
                    Row(
                      children: [
                        OutlinedButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: otp));
                            HapticFeedback.mediumImpact();
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(
                                content: Text('OTP code copied to clipboard!'),
                                duration: Duration(seconds: 2),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('Copy'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF0F172A),
                            side: const BorderSide(color: Color(0xFFCBD5E1), width: 1.5),
                            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () => Navigator.pop(ctx),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0F172A),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              elevation: 2,
                            ),
                            child: const Text('Done', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Syncs the current FCM token with Django backend
  static Future<void> syncFcmToken() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      var token = prefs.getString('fcm_token');
      if (token == null || token.isEmpty) {
        try {
          token = await _firebaseMessaging.getToken();
          if (token != null && token.isNotEmpty) {
            await prefs.setString('fcm_token', token);
          }
        } catch (_) {}
      }
      if (token == null || token.isEmpty) return;

      String lastAccountType = prefs.getString('lastAccountType') ?? '';
      if (lastAccountType.isEmpty) {
        if (prefs.getBool('isLoggedIn') == true || prefs.getBool('isCompanyLoggedIn') == true) {
          lastAccountType = 'company';
        } else if (prefs.getBool('isEndUserLoggedIn') == true) {
          lastAccountType = 'enduser';
        } else if (prefs.getBool('isExecutiveLoggedIn') == true) {
          lastAccountType = 'executive';
        } else if (prefs.getBool('isSupplierLoggedIn') == true) {
          lastAccountType = 'supplier';
        } else if (prefs.getBool('isManagerLoggedIn') == true) {
          lastAccountType = 'manager';
        }
      }

      int userId = 0;
      String userType = lastAccountType;

      if (lastAccountType == 'enduser') {
        userId = prefs.getInt('endUserId') ?? prefs.getInt('enduserid') ?? prefs.getInt('userId') ?? 0;
      } else if (lastAccountType == 'company') {
        userId = prefs.getInt('companyId') ?? prefs.getInt('companyid') ?? prefs.getInt('loggedInUserId') ?? prefs.getInt('userId') ?? 0;
      } else if (lastAccountType == 'supplier') {
        userId = prefs.getInt('supplierUserId') ?? prefs.getInt('supplieruserid') ?? prefs.getInt('supplierId') ?? prefs.getInt('userId') ?? 0;
      } else if (lastAccountType == 'executive') {
        userId = prefs.getInt('executiveId') ?? prefs.getInt('executiveid') ?? 0;
      } else if (lastAccountType == 'manager') {
        userId = prefs.getInt('managerId') ?? prefs.getInt('managerid') ?? 0;
      }

      if (userId == 0 && userType.isEmpty) return;

      final url = '${BaseService.baseUrl}/update-fcm-token/';
      final authHeaders = await BaseService.authenticatedHeaders();

      Future<void> sendTokenUpdate(int uId, String uType) async {
        if (uId <= 0 || uType.isEmpty) return;
        try {
          final res = await http.post(
            Uri.parse(url),
            headers: authHeaders,
            body: jsonEncode({
              'fcm_token': token,
              'user_id': uId,
              'user_type': uType,
            }),
          );
          debugPrint('[FCM] Token sync response for $uType #$uId: ${res.statusCode}');
        } catch (e) {
          debugPrint('[FCM] Error updating token for $uType #$uId: $e');
        }
      }

      // 1. Sync primary detected role
      int primaryUserId = 0;
      if (lastAccountType == 'enduser') {
        primaryUserId = prefs.getInt('endUserId') ?? prefs.getInt('enduserid') ?? prefs.getInt('userId') ?? 0;
      } else if (lastAccountType == 'company') {
        primaryUserId = prefs.getInt('companyId') ?? prefs.getInt('companyid') ?? prefs.getInt('loggedInUserId') ?? prefs.getInt('userId') ?? 0;
      } else if (lastAccountType == 'supplier') {
        primaryUserId = prefs.getInt('supplierUserId') ?? prefs.getInt('supplieruserid') ?? prefs.getInt('supplierId') ?? prefs.getInt('userId') ?? 0;
      } else if (lastAccountType == 'executive') {
        primaryUserId = prefs.getInt('executiveId') ?? prefs.getInt('executiveid') ?? 0;
      } else if (lastAccountType == 'manager') {
        primaryUserId = prefs.getInt('managerId') ?? prefs.getInt('managerid') ?? 0;
      }

      if (primaryUserId > 0 && lastAccountType.isNotEmpty) {
        await sendTokenUpdate(primaryUserId, lastAccountType);
      }
    } catch (e) {
      debugPrint('[FCM] Failed to sync FCM token: $e');
    }
  }

  /// Delete FCM token on logout to ensure no push notifications leak to subsequent accounts on this device
  static Future<void> deleteFcmTokenOnLogout() async {
    try {
      _messagePollingTimer?.cancel();
      _knownFingerprints.clear();
      _knownUpdatedAt.clear();
      _hasInitializedWatcher = false;
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('fcm_token');
      if (token != null && token.isNotEmpty) {
        final url = '${BaseService.baseUrl}/delete-fcm-token/';
        await http.post(
          Uri.parse(url),
          headers: BaseService.jsonHeaders,
          body: jsonEncode({'fcm_token': token}),
        ).timeout(const Duration(seconds: 3));
      }
    } catch (e) {
      debugPrint('[FCM] Error deleting token on logout: $e');
    }
  }

  static int _getPrefInt(SharedPreferences prefs, String key) {
    try {
      final val = prefs.get(key);
      if (val is int) return val;
      if (val is String) return int.tryParse(val) ?? 0;
      if (val is double) return val.toInt();
    } catch (_) {}
    return 0;
  }

  /// Starts polling watcher to ensure instant heads-up notifications for all incoming messages
  static void startMessageWatcher() {
    _messagePollingTimer?.cancel();
    _messagePollingTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      await _checkNewIncomingMessages();
    });
  }

  /// Call this after login to reset watcher state and begin fresh polling for the new user
  static void restartForNewUser() {
    _knownFingerprints.clear();
    _knownUpdatedAt.clear();
    _hasInitializedWatcher = false;
    startMessageWatcher();
  }

  static Future<void> _checkNewIncomingMessages() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      String lastAccountType = prefs.getString('lastAccountType') ?? '';
      if (lastAccountType.isEmpty) {
        if (prefs.getBool('isLoggedIn') == true || prefs.getBool('isCompanyLoggedIn') == true) {
          lastAccountType = 'company';
        } else if (prefs.getBool('isEndUserLoggedIn') == true) {
          lastAccountType = 'enduser';
        } else if (prefs.getBool('isExecutiveLoggedIn') == true) {
          lastAccountType = 'executive';
        } else if (prefs.getBool('isSupplierLoggedIn') == true) {
          lastAccountType = 'supplier';
        } else if (prefs.getBool('isManagerLoggedIn') == true) {
          lastAccountType = 'manager';
        }
      }
      if (lastAccountType.isEmpty) return;

      List<dynamic> convs = [];
      if (lastAccountType == 'enduser') {
        int enduserId = _getPrefInt(prefs, 'endUserId');
        if (enduserId == 0) enduserId = _getPrefInt(prefs, 'userId');
        if (enduserId == 0) enduserId = _getPrefInt(prefs, 'enduserid');
        if (enduserId == 0) enduserId = _getPrefInt(prefs, 'loggedInUserId');
        if (enduserId > 0) {
          convs = await ChatService.getEndUserConversations(enduserId).catchError((_) => []);
        }
      } else if (lastAccountType == 'company') {
        int companyId = _getPrefInt(prefs, 'companyId');
        if (companyId == 0) companyId = _getPrefInt(prefs, 'companyid');
        if (companyId == 0) companyId = _getPrefInt(prefs, 'loggedInUserId');
        if (companyId == 0) companyId = _getPrefInt(prefs, 'userId');
        final int buyerEndUserId = _getPrefInt(prefs, 'company_buyer_enduser_id');

        if (companyId > 0) {
          // Poll for active Due Date Extension OTP for Store Owner
          try {
            final pending = await CommitmentService.getPendingExtensionOtp(companyId);
            if (pending['has_pending'] == true) {
              final otpId = int.tryParse(pending['otp_id']?.toString() ?? '0') ?? 0;
              final otp = (pending['otp'] ?? '').toString();
              pendingOtpNotifier.value = pending;
              if (otp.isNotEmpty && (_lastShownOtpId == null || _lastShownOtpId != otpId)) {
                _lastShownOtpId = otpId;
                final billNo = (pending['bill_no'] ?? pending['bill_id'] ?? '').toString();
                final extensionDays = (pending['extension_days'] ?? '7').toString();
                final tokenCost = (pending['token_cost'] ?? '0').toString();
                final newDueDate = (pending['new_due_date'] ?? '').toString();

                showNotification(
                  id: 99900 + (otpId % 1000),
                  title: 'Approval OTP Requested',
                  body: 'OTP: $otp for Bill #$billNo (+$extensionDays Days)',
                  data: {
                    'type': 'due_extension_otp',
                    'otp': otp,
                    'bill_no': billNo,
                    'extension_days': extensionDays,
                    'token_cost': tokenCost,
                    'new_due_date': newDueDate,
                  },
                );

                final ctx = navigatorKey?.currentContext;
                if (ctx != null) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    showDueDateOtpDialog(
                      ctx,
                      otp: otp,
                      billNo: billNo,
                      extensionDays: extensionDays,
                      tokenCost: tokenCost,
                      newDueDate: newDueDate,
                    );
                  });
                }
              }
            } else {
              pendingOtpNotifier.value = null;
            }
          } catch (_) {}

          final futures = <Future<List<dynamic>>>[
            ChatService.getCompanyConversations(companyId).catchError((_) => []),
            ChatService.getCompanyExecutiveConversations(companyId).catchError((_) => []),
          ];
          if (buyerEndUserId > 0) {
            futures.add(ChatService.getEndUserConversations(buyerEndUserId).catchError((_) => []));
          }
          final res = await Future.wait(futures);
          convs = [...res[0], ...res[1], if (buyerEndUserId > 0) ...res[2]];
        }
      } else if (lastAccountType == 'executive') {
        final execId = _getPrefInt(prefs, 'executiveId');
        if (execId > 0) {
          convs = await ChatService.getExecutiveConversations(execId).catchError((_) => []);
        }
      } else if (lastAccountType == 'supplier') {
        // Supplier watcher: polls supplier conversations (connection requests, orders, bills, messages)
        final suppUserId = _getPrefInt(prefs, 'supplierUserId');
        final suppId = _getPrefInt(prefs, 'supplierId');
        final effectiveSuppId = suppUserId > 0 ? suppUserId : suppId;
        if (effectiveSuppId > 0) {
          convs = await ChatService.getSupplierDirectConversations(effectiveSuppId)
              .catchError((_) => []);
        }
      } else if (lastAccountType == 'manager') {
        // Manager watcher: polls monitored conversations
        final mgrId = _getPrefInt(prefs, 'managerId');
        if (mgrId > 0) {
          convs = await ChatService.getManagerMonitoredConversations(mgrId)
              .catchError((_) => []);
        }
      }

      if (convs.isEmpty) return;

      for (final c in convs) {
        if (c is! Map) continue;
        final cId = int.tryParse(c['conversation_id']?.toString() ?? c['id']?.toString() ?? '0') ?? 0;
        final companyId = int.tryParse(c['company_id']?.toString() ?? c['companyid']?.toString() ?? '0') ?? 0;
        final enduserId = int.tryParse(c['enduser_id']?.toString() ?? c['enduserid']?.toString() ?? c['endsuerid']?.toString() ?? '') ?? 0;
        final execId = int.tryParse(c['executive_id']?.toString() ?? c['executiveid']?.toString() ?? c['effective_user_id']?.toString() ?? '') ?? 0;
        final convKey = cId > 0 ? 'cid_$cId' : 'comp_${companyId}_end_${enduserId}_exec_$execId';

        final lastMsg = (c['last_message'] ?? c['text_content'] ?? c['message'] ?? c['text'] ?? '').toString();
        final updatedAt = (c['updated_at'] ?? c['last_message_time'] ?? c['timestamp'] ?? '').toString();

        // When last_message is empty (common for voice/image), fetch the actual last message
        // BUT only when updatedAt has actually changed to avoid excessive API calls
        final prevUpdatedAt = _knownUpdatedAt[convKey];
        final bool updatedAtChanged = prevUpdatedAt == null || (updatedAt.isNotEmpty && prevUpdatedAt != updatedAt);
        _knownUpdatedAt[convKey] = updatedAt.isNotEmpty ? updatedAt : (prevUpdatedAt ?? '');

        // Extract unread info early — needed to decide whether to fetch messages
        final unreadCount = int.tryParse(c['unread_count']?.toString() ?? '0') ?? 0;
        final bool hasUnread = c['has_unread'] == true || c['is_read'] == false || unreadCount > 0;

        Map<String, dynamic>? resolvedMsg;
        // Fetch real last message when: (a) last_message is empty AND updatedAt changed, OR
        // (b) last_message is empty AND we have unread (updatedAt might not be reliable)
        if (lastMsg.isEmpty && cId > 0 && _hasInitializedWatcher && (updatedAtChanged || unreadCount > 0)) {
          try {
            final msgs = await ChatService.getConversationMessages(cId, markRead: false);
            if (msgs.isNotEmpty) {
              resolvedMsg = Map<String, dynamic>.from(msgs.last as Map);
            }
          } catch (_) {}
        }

        // Use resolved message fields if available
        final resolvedText = resolvedMsg != null
            ? (resolvedMsg['text_content']?.toString() ?? resolvedMsg['message']?.toString() ?? '').trim()
            : lastMsg;
        final resolvedAudioUrl = resolvedMsg?['audio_url']?.toString() ?? resolvedMsg?['audio_file']?.toString();
        final resolvedImageUrl = resolvedMsg?['image_url']?.toString() ?? resolvedMsg?['image_file']?.toString();
        final resolvedSenderType = resolvedMsg?['sender_type']?.toString().toLowerCase().trim();

        final bool hasAudio = c['has_audio'] == true ||
            c['has_audio']?.toString().toLowerCase() == 'true' ||
            c['has_audio'] == 1 ||
            c['audio_file'] != null ||
            c['audio_url'] != null ||
            (resolvedAudioUrl != null && resolvedAudioUrl.isNotEmpty) ||
            resolvedText.contains('.m4a') ||
            resolvedText.contains('.opus') ||
            resolvedText.contains('.ogg') ||
            resolvedText.contains('.mp3');

        final bool hasImage = c['has_image'] == true ||
            c['has_image']?.toString().toLowerCase() == 'true' ||
            c['has_image'] == 1 ||
            c['image_file'] != null ||
            c['image_url'] != null ||
            (resolvedImageUrl != null && resolvedImageUrl.isNotEmpty) ||
            resolvedText.startsWith('http') && (resolvedText.endsWith('.jpg') || resolvedText.endsWith('.png') || resolvedText.endsWith('.jpeg') || resolvedText.endsWith('.webp'));

        // Bill messages always start with '🧾 Order Bill' (set by _sendBillMessage in chat_screen.dart)
        final String effectiveMsg = resolvedText.isNotEmpty ? resolvedText : lastMsg;
        final bool isBill = effectiveMsg.startsWith('🧾 Order Bill') ||
            effectiveMsg.startsWith('🧾 ORDER BILL') ||
            effectiveMsg.contains('💰 Total Amount:') ||
            (effectiveMsg.contains('🧾') && effectiveMsg.toLowerCase().contains('order bill')) ||
            c['is_bill'] == true ||
            c['is_bill']?.toString().toLowerCase() == 'true';

        final bool isOrderAccepted = effectiveMsg.contains('Order Accepted') ||
            effectiveMsg.toLowerCase().contains('accepted your order') ||
            effectiveMsg.toLowerCase().contains('order has been accepted');

        final bool isOrderDeclined = effectiveMsg.toLowerCase().contains('order declined') ||
            effectiveMsg.toLowerCase().contains('declined');

        // Determine the effective sender: prefer resolved message sender type over conversation summary
        final lastMsgId = int.tryParse(c['last_message_id']?.toString() ?? resolvedMsg?['id']?.toString() ?? '0') ?? 0;
        final String? explicitLastSender = c['last_message_sender']?.toString().toLowerCase().trim();
        final String? effectiveSender = (resolvedSenderType != null && resolvedSenderType.isNotEmpty)
            ? resolvedSenderType
            : explicitLastSender;

        if (cId <= 0 && companyId <= 0) continue;
        // Only skip if NOTHING changed AND no content — if updatedAt changed, always process
        if (!updatedAtChanged && effectiveMsg.isEmpty && !hasAudio && !hasImage && !hasUnread && resolvedMsg == null) continue;

        final currentFingerprint = '${lastMsgId}_${effectiveMsg}_${updatedAt}_${hasAudio}_${hasImage}_${unreadCount}_$hasUnread';

        // On first cold-start run, seed fingerprints without triggering alerts
        if (!_hasInitializedWatcher) {
          _knownFingerprints[convKey] = currentFingerprint;
          continue;
        }

        final prevFingerprint = _knownFingerprints[convKey];
        _knownFingerprints[convKey] = currentFingerprint;

        // Role-based notification check
        // effectiveSender = who sent the LAST message
        // lastAccountType = who is LOGGED IN right now (the recipient)
        bool shouldNotify = false;
        if (lastAccountType == 'enduser') {
          // End users NEVER get notified for their own placed orders
          if (effectiveMsg.startsWith('🛍️ New Order') || (effectiveMsg.contains('New Order') && !effectiveMsg.contains('🧾'))) {
            shouldNotify = false;
          } else if (effectiveSender == 'enduser') {
            // Their own sent message
            shouldNotify = false;
          } else {
            // Bill, voice, image, text, accepted/declined all from company -> notify
            shouldNotify = true;
          }
        } else if (lastAccountType == 'company') {
          // Only suppress if the company itself sent the last message
          if (effectiveSender == 'company') {
            shouldNotify = false;
          } else {
            // Bills, acceptances, orders, voice, images FROM customer/executive/supplier → notify
            shouldNotify = true;
          }
        } else if (lastAccountType == 'executive') {
          // Executive should be notified for messages from company, not their own
          if (effectiveSender == 'executive' || effectiveSender == 'company_executive') {
            shouldNotify = false;
          } else {
            shouldNotify = true;
          }
        } else {
          // supplier, manager, etc. — notify if sender is NOT themselves
          if (effectiveSender != null && effectiveSender.isNotEmpty) {
            shouldNotify = effectiveSender != lastAccountType;
          } else {
            // No sender info — use updatedAt change + unread as signal
            shouldNotify = updatedAtChanged && (unreadCount > 0 || hasUnread);
          }
        }

        final isNewOrChanged = (prevFingerprint != null && prevFingerprint != currentFingerprint) ||
            (prevFingerprint == null && hasUnread);
        final isNotCurrentlyViewing = cId == 0 || cId != currentActiveConversationId;

        if (isNewOrChanged && shouldNotify && isNotCurrentlyViewing) {
          // Resolve proper sender name according to current user's role
          String senderName;
          if (lastAccountType == 'enduser') {
            senderName = (c['company_name'] ?? c['companyname'] ?? 'Store').toString();
          } else if (lastAccountType == 'company') {
            // Could be enduser, executive, or supplier messaging the company
            final execName = (c['executive_name'] ?? c['executivename'] ?? '').toString().trim();
            final suppName = (c['supplier_name'] ?? c['suppliername'] ?? '').toString().trim();
            final userName = (c['enduser_name'] ?? c['customer_name'] ?? c['username'] ?? '').toString().trim();
            senderName = execName.isNotEmpty
                ? execName
                : (suppName.isNotEmpty ? suppName : (userName.isNotEmpty ? userName : 'Customer'));
          } else if (lastAccountType == 'executive') {
            senderName = (c['company_name'] ?? c['companyname'] ?? 'Company').toString();
          } else {
            senderName = (c['company_name'] ?? c['enduser_name'] ?? c['sender_name'] ?? 'User').toString();
          }

          final lowerSender = senderName.toLowerCase();
          if (lowerSender == 'text message' || lowerSender == 'text_message' || lowerSender == 'notification') {
            senderName = lastAccountType == 'company' ? 'Customer' : 'Store';
          }

          String title = senderName; // Name of sender ALWAYS on TOP
          String body;
          String type = 'chat';

          if (isBill) {
            type = 'invoice';
            body = 'Order Invoice & Bill Ready\nTap to view details.';
          } else if (isOrderAccepted) {
            type = 'order_accepted';
            body = 'Accepted your order\nThe store is preparing your invoice.';
          } else if (isOrderDeclined) {
            type = 'order_declined';
            body = 'Declined your order';
          } else if (hasAudio) {
            type = 'voice';
            body = 'Voice message';
          } else if (hasImage) {
            type = 'image';
            body = 'Photo';
          } else if ((effectiveMsg.contains('New Order') || effectiveMsg.contains('🛍')) && lastAccountType != 'enduser') {
            type = 'order';
            body = 'Placed a new order\nTap to view details and accept.';
          } else {
            final clean = effectiveMsg.trim();
            if (clean.toLowerCase() == 'text message' || clean.toLowerCase() == 'text_message') {
              body = 'Sent a message';
            } else {
              body = clean.isNotEmpty ? clean : 'Sent a message';
            }
          }

          // Deduplicate: Don't show if FCM push or previous run already showed it
          if (_isDuplicateNotification(cId, title, body)) {
            continue;
          }

          final int notifId = cId > 0 ? (20000 + cId) : (DateTime.now().millisecondsSinceEpoch % 100000);
          final supId = int.tryParse(c['supplier_id']?.toString() ?? c['supplierid']?.toString() ?? '') ?? 0;
          final suId = int.tryParse(c['supplier_user_id']?.toString() ?? c['supplieruserid']?.toString() ?? '') ?? 0;
          final convType = (c['conversation_type'] ?? '').toString();
          final connStatus = (c['connection_status'] ?? '').toString();

          await showNotification(
            id: notifId,
            title: title,
            body: body,
            data: {
              'type': type,
              'conversation_id': cId,
              'conversation_type': convType,
              'connection_status': connStatus,
              'company_id': companyId,
              'enduser_id': enduserId,
              'executive_id': execId,
              if (supId > 0) 'supplier_id': supId,
              if (suId > 0) 'supplier_user_id': suId,
              'sender_type': lastAccountType,
              'title_name': senderName,
            },
          );
        }
      }

      _hasInitializedWatcher = true;
    } catch (e) {
      debugPrint('Error during message notification check: $e');
    }
  }
}
