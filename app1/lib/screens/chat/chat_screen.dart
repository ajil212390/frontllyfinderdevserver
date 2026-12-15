import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../services/api_service.dart';
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'dart:async';
import 'dart:convert';
import '../../widgets/custom_snackbar.dart';
import '../../widgets/audio_waveform_widget.dart';
import '../../widgets/frontlly_coin_badge.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/product.dart';
import '../company/company_glass_theme.dart';
import '../company/company_store_profile_screen.dart';
import '../supplier/import_supplier_products_screen.dart';
import '../supplier/supplier_profile_screen.dart';
part 'chat_screen_typing_dots.dart';
part 'chat_screen_catalog.dart';
part 'chat_screen_quick_order.dart';

class ChatScreen extends StatefulWidget {
  final int conversationId;
  final int companyId;
  final int? enduserId;
  final int? executiveId;
  final int? supplierId;
  final int? supplierUserId;
  final String titleName;
  final String senderType; // 'company', 'enduser', 'executive', or 'supplier'
  final String? targetPhone;
  final bool isReadOnly;
  final bool isDirectSupplierConv;
  final String? initialConnectionStatus;

  const ChatScreen({
    Key? key,
    required this.conversationId,
    required this.companyId,
    this.enduserId,
    this.executiveId,
    this.supplierId,
    this.supplierUserId,
    required this.titleName,
    required this.senderType,
    this.targetPhone,
    this.isReadOnly = false,
    this.isDirectSupplierConv = false,
    this.initialConnectionStatus,
  }) : super(key: key);

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  List<dynamic> _messages = [];
  bool _isLoading = true;
  bool _isSending = false;
  String? _contactPhone;

  // Audio recording
  late final AudioRecorder _audioRecorder;
  bool _isRecording = false;
  bool _isRecordingLocked = false;
  bool _showMicAlert = false;
  bool _showScrollToBottom = false;
  String? _previewAudioPath;
  int _recordDurationSeconds = 0;
  double _dragOffset = 0.0;
  Timer? _recordTimer;
  Timer? _pollingTimer;
  StreamSubscription<Amplitude>? _amplitudeSubscription;
  List<double> _recordedAmplitudes = [];

  // Audio playing
  final AudioPlayer _audioPlayer = AudioPlayer();
  String? _currentlyPlayingUrl;
  Duration? _currentlyPlayingDuration;
  double _playbackProgress = 0.0;
  StreamSubscription? _posSub;
  StreamSubscription? _durSub;

  int? _highlightedMessageId;
  Timer? _highlightTimer;
  final Map<int, GlobalKey> _messageKeys = {};
  final Map<String, String> _localImageCache = {};
  final Map<String, String> _localAudioCache = {};

  // Reply to message & Typing indicator
  Map<String, dynamic>? _replyingToMessage;
  bool _isOtherTyping = false;
  Timer? _typingDebounceTimer;
  final FocusNode _inputFocusNode = FocusNode();

  // End-user in-chat product search & quick order state
  bool _isProductSearchMode = false;
  final TextEditingController _productSearchController = TextEditingController();
  final FocusNode _productSearchFocusNode = FocusNode();
  List<Product> _companyProducts = [];
  bool _isLoadingCompanyProducts = false;
  bool _hasLoadedCompanyProducts = false;
  final Map<int, _QuickCartEntry> _quickOrderCart = {};
  int? _buyerCompanyId;
  String? _contactAvatarUrl;

  void _updateChatState(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  int _conversationId = 0;
  int _companyId = 0;
  int? _enduserId;
  int? _executiveId;
  int? _supplierId;
  int? _supplierUserId;
  String _connectionStatus = 'none';
  bool _isRespondingToRequest = false;
  Map<String, dynamic> _directSupplierDetails = {};

  int _coinsBalance = 0;
  bool _isVerifiedCustomer = true;
  int _completedOrdersCount = 0;
  bool _isConfirmingOrder = false;
  int? _packingOrderId;
  int? _deliveringOrderId;

  bool _isCurrentUserExecutive = false;

  bool get _isExecutive =>
      widget.senderType == 'executive' ||
      _isCurrentUserExecutive ||
      (widget.executiveId != null && widget.executiveId! > 0 && widget.senderType != 'company');

  bool get _isCompanyToExecChat =>
      widget.senderType == 'company' &&
      ((_executiveId != null && _executiveId! > 0) || (widget.executiveId != null && widget.executiveId! > 0));

  bool get _isDirectSupplierConversation =>
      widget.isDirectSupplierConv ||
      widget.senderType == 'supplier' ||
      (_supplierUserId != null && _supplierUserId! > 0);

  bool get _isExecutiveOrB2BChat =>
      _isExecutive ||
      _isCompanyToExecChat ||
      _isDirectSupplierConversation ||
      widget.senderType == 'executive' ||
      ((_executiveId != null && _executiveId! > 0) || (widget.executiveId != null && widget.executiveId! > 0)) ||
      ((_supplierId != null && _supplierId! > 0) || (widget.supplierId != null && widget.supplierId! > 0));

  String _getMediaUrl(String? url) {
    if (url == null || url.trim().isEmpty) return '';
    final trimmed = url.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    final baseUrl = ApiService.baseUrl.replaceAll('/api', '').replaceAll(RegExp(r'/+$'), '');
    if (trimmed.startsWith('/media/')) {
      return '$baseUrl$trimmed';
    }
    if (trimmed.startsWith('media/')) {
      return '$baseUrl/$trimmed';
    }
    if (trimmed.startsWith('/')) {
      return '$baseUrl$trimmed';
    }
    return '$baseUrl/media/$trimmed';
  }

  @override
  void initState() {
    super.initState();
    ApiService.syncFcmToken();
    _checkExecutiveUser();
    _conversationId = widget.conversationId;
    _companyId = widget.companyId;
    _enduserId = widget.enduserId;
    _executiveId = widget.executiveId;
    _supplierId = widget.supplierId;
    _supplierUserId = widget.supplierUserId;
    _connectionStatus = widget.initialConnectionStatus ?? 'none';
    _markCustomerAsAcceptedForCompany();
    _loadContactAvatar();
    if ((_companyId > 0 || widget.companyId > 0) && !_isExecutiveOrB2BChat) {
      unawaited(_ensureCompanyProductsLoaded());
    }
    FcmService.currentActiveConversationId = widget.conversationId;
    _audioRecorder = AudioRecorder();
    _loadMessages();
    _fetchWallet();
    if (_enduserId == null || _enduserId == 0) {
      SharedPreferences.getInstance().then((prefs) {
        if (!mounted) return;
        final eu = prefs.getInt('endUserId') ?? prefs.getInt('userId') ?? prefs.getInt('enduserid') ?? prefs.getInt('loggedInUserId');
        final isEndUserAccount = prefs.getBool('isEndUserLoggedIn') ?? false;
        final myCompId = isEndUserAccount ? null : prefs.getInt('companyId');
        setState(() {
          if (eu != null && eu > 0) _enduserId = eu;
          if (myCompId != null && myCompId > 0) _buyerCompanyId = myCompId;
        });
        if (eu != null && eu > 0) _fetchWallet();
      });
    } else {
      SharedPreferences.getInstance().then((prefs) {
        if (!mounted) return;
        final isEndUserAccount = prefs.getBool('isEndUserLoggedIn') ?? false;
        final myCompId = isEndUserAccount ? null : prefs.getInt('companyId');
        if (myCompId != null && myCompId > 0) {
          setState(() => _buyerCompanyId = myCompId);
        }
      });
    }

    _pollingTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted && !_isRecording) {
        _loadMessages(isPolling: true);
      }
    });

    _contactPhone = widget.targetPhone?.trim();
    _fetchContactPhone();

    _scrollController.addListener(() {
      if (!_scrollController.hasClients) return;
      final bool isAway = _scrollController.offset > 200;
      if (isAway && !_showScrollToBottom) {
        setState(() => _showScrollToBottom = true);
      } else if (!isAway && _showScrollToBottom) {
        setState(() => _showScrollToBottom = false);
      }
    });
  }

  @override
  void dispose() {
    if (FcmService.currentActiveConversationId == widget.conversationId) {
      FcmService.currentActiveConversationId = null;
    }
    _pollingTimer?.cancel();
    _recordTimer?.cancel();
    _highlightTimer?.cancel();
    _typingDebounceTimer?.cancel();
    _amplitudeSubscription?.cancel();
    _audioRecorder.dispose();
    _posSub?.cancel();
    _durSub?.cancel();
    _audioPlayer.dispose();
    _textController.dispose();
    _inputFocusNode.dispose();
    _productSearchController.dispose();
    _productSearchFocusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadContactAvatar() async {
    final cid = _companyId > 0 ? _companyId : widget.companyId;
    if (cid <= 0) return;
    if (widget.senderType != 'enduser' && !_isExecutive) return;
    try {
      final details = await CompanyService.fetchCompanyById(cid);
      if (details == null || !mounted) return;
      final url =
          (details['companylogourl'] ?? details['company_logo_url'] ?? '')
              .toString()
              .trim();
      if (url.isNotEmpty) {
        setState(() => _contactAvatarUrl = url);
      }
    } catch (_) {}
  }

  Future<void> _checkExecutiveUser() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final isExec = prefs.getBool('isExecutiveLoggedIn') == true ||
          prefs.getString('lastAccountType') == 'executive' ||
          (prefs.getInt('executiveId') != null && prefs.getInt('executiveId')! > 0);
      if (isExec && mounted) {
        setState(() => _isCurrentUserExecutive = true);
      }
    } catch (_) {}
  }

  Future<void> _fetchContactPhone() async {
    try {
      final effConvId = widget.conversationId > 0 ? widget.conversationId : _conversationId;
      final effCompanyId = _companyId > 0 ? _companyId : widget.companyId;
      final effEndUserId = _enduserId ?? widget.enduserId;
      final effExecutiveId = _executiveId ?? widget.executiveId;

      final details = await ApiService.getConversationDetails(
        conversationId: effConvId,
        companyId: effCompanyId,
        enduserId: effEndUserId,
        executiveId: effExecutiveId,
      );
      if (details != null && mounted) {
        if (_companyId == 0) {
          final comp = int.tryParse(details['company_id']?.toString() ?? details['companyid']?.toString() ?? '0') ?? 0;
          if (comp > 0) setState(() => _companyId = comp);
        }
        if (_enduserId == null || _enduserId == 0) {
          final eu = int.tryParse(details['enduser_id']?.toString() ?? details['endsuerid']?.toString() ?? details['enduserid']?.toString() ?? '');
          if (eu != null && eu > 0) setState(() => _enduserId = eu);
        }
        if (_executiveId == null || _executiveId == 0) {
          final ex = int.tryParse(details['executive_id']?.toString() ?? details['executiveid']?.toString() ?? details['effective_user_id']?.toString() ?? '');
          if (ex != null && ex > 0) setState(() => _executiveId = ex);
        }
        if (_supplierId == null || _supplierId == 0) {
          final sId = int.tryParse(details['supplier_id']?.toString() ?? details['supplierid']?.toString() ?? '');
          if (sId != null && sId > 0) setState(() => _supplierId = sId);
        }
        final respSuId = int.tryParse(details['supplier_user_id']?.toString() ?? '');
        if ((_supplierUserId == null || _supplierUserId == 0) && respSuId != null && respSuId > 0) {
          setState(() => _supplierUserId = respSuId);
        }
        final respConnStatus = (details['connection_status'] ?? '').toString().trim();
        if (respConnStatus.isNotEmpty) {
          setState(() => _connectionStatus = respConnStatus);
        }
        if (details['is_direct_supplier_conv'] == true) {
          setState(() => _directSupplierDetails = Map<String, dynamic>.from(details));
          final avatarUrl = widget.senderType == 'supplier'
              ? (details['company_logo_url'] ?? '').toString().trim()
              : (details['supplier_logo_url'] ?? '').toString().trim();
          if (avatarUrl.isNotEmpty) {
            setState(() => _contactAvatarUrl = avatarUrl);
          }
        }

        String? phone;
        if (widget.senderType == 'enduser' ||
            widget.senderType == 'executive' ||
            widget.senderType == 'supplier') {
          phone = details['company_phone']?.toString();
        } else if (widget.senderType == 'company') {
          if (details['is_direct_supplier_conv'] == true || _isDirectSupplierConversation) {
            phone = details['supplier_phone']?.toString();
          } else if ((_executiveId ?? widget.executiveId) != null && (_executiveId ?? widget.executiveId)! > 0) {
            phone = details['executive_phone']?.toString();
          } else {
            phone = details['enduser_phone']?.toString();
          }
        }
        if (phone != null && phone.trim().isNotEmpty) {
          setState(() => _contactPhone = phone!.trim());
          return;
        }
      }

      // Fallback: If company phone still needed
      final finalCompId = _companyId > 0 ? _companyId : widget.companyId;
      if ((_contactPhone == null || _contactPhone!.isEmpty) &&
          (widget.senderType == 'enduser' || widget.senderType == 'executive') &&
          finalCompId != 0) {
        final companies = await ApiService.fetchCompanies();
        final company = companies.firstWhere(
          (c) => c['companyid'] == finalCompId,
          orElse: () => {},
        );
        if (company.isNotEmpty && company['companyphonenumber'] != null && mounted) {
          setState(() => _contactPhone = company['companyphonenumber'].toString().trim());
        }
      }
    } catch (e) {
      debugPrint('Error fetching contact phone: $e');
    }
  }

  void _markCustomerAsAcceptedForCompany() async {
    final int compId = _companyId > 0 ? _companyId : widget.companyId;
    if (compId <= 0 || widget.senderType != 'company') return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_conversationId > 0) {
        final list = prefs.getStringList('accepted_requests_$compId') ?? [];
        if (!list.contains(_conversationId.toString())) {
          list.add(_conversationId.toString());
          await prefs.setStringList('accepted_requests_$compId', list);
        }
      }
      final eu = _enduserId ?? widget.enduserId;
      if (eu != null && eu > 0) {
        final custList = prefs.getStringList('accepted_customers_$compId') ?? [];
        if (!custList.contains(eu.toString())) {
          custList.add(eu.toString());
          await prefs.setStringList('accepted_customers_$compId', custList);
        }
      }
      final name = widget.titleName.trim().toLowerCase();
      if (name.isNotEmpty && !name.contains('supplier') && !name.contains('executive')) {
        final nameList = prefs.getStringList('accepted_customer_names_$compId') ?? [];
        if (!nameList.contains(name)) {
          nameList.add(name);
          await prefs.setStringList('accepted_customer_names_$compId', nameList);
        }
      }
    } catch (_) {}
  }

  Future<void> _callContact() async {
    HapticFeedback.selectionClick();
    String? phone = _contactPhone?.trim();
    if (phone != null && phone.isNotEmpty) {
      final cleanPhone = phone.replaceAll(RegExp(r'[^0-9+]'), '');
      final url = Uri.parse('tel:$cleanPhone');
      if (await canLaunchUrl(url)) {
        await launchUrl(url);
        return;
      }
    }

    // Try fetching contact phone if not yet loaded
    await _fetchContactPhone();
    phone = _contactPhone?.trim();
    if (phone != null && phone.isNotEmpty) {
      final cleanPhone = phone.replaceAll(RegExp(r'[^0-9+]'), '');
      final url = Uri.parse('tel:$cleanPhone');
      if (await canLaunchUrl(url)) {
        await launchUrl(url);
        return;
      }
    }

    if (mounted) {
      CustomSnackBar.show(
        context: context,
        message: 'Phone number not available for this contact.',
        isError: true,
      );
    }
  }

  Future<void> _loadMessages({bool isPolling = false}) async {
    if (!isPolling && _messages.isEmpty) {
      if (mounted) setState(() => _isLoading = true);
    }
    if (_conversationId == 0) {
      if (widget.senderType == 'enduser' && widget.enduserId != null && widget.enduserId! > 0) {
        final convs = await ApiService.getEndUserConversations(
          widget.enduserId!,
        );
        try {
          final existing = convs.firstWhere(
            (c) => c['company_id']?.toString() == widget.companyId.toString() ||
                   c['companyid']?.toString() == widget.companyId.toString(),
          );
          _conversationId = int.tryParse(existing['conversation_id']?.toString() ?? existing['id']?.toString() ?? '0') ?? 0;
        } catch (e) {
          // No conversation found
        }
      } else if (widget.senderType == 'executive' && widget.executiveId != null && widget.executiveId! > 0) {
        final convs = await ApiService.getExecutiveConversations(
          widget.executiveId!,
        );
        try {
          final existing = convs.firstWhere(
            (c) => c['company_id']?.toString() == widget.companyId.toString() ||
                   c['companyid']?.toString() == widget.companyId.toString(),
          );
          _conversationId = int.tryParse(existing['conversation_id']?.toString() ?? existing['id']?.toString() ?? '0') ?? 0;
        } catch (e) {
          // No conversation found
        }
      } else if (widget.senderType == 'company') {
        if (widget.executiveId != null && widget.executiveId! > 0) {
          final convs = await ApiService.getCompanyExecutiveConversations(
            widget.companyId,
          );
          try {
            final existing = convs.firstWhere(
              (c) => c['executive_id']?.toString() == widget.executiveId.toString() ||
                     c['id']?.toString() == widget.executiveId.toString(),
            );
            _conversationId = int.tryParse(existing['conversation_id']?.toString() ?? existing['id']?.toString() ?? '0') ?? 0;
          } catch (e) {
            // No conversation found
          }
        } else if (widget.enduserId != null && widget.enduserId! > 0) {
          final convs = await ApiService.getCompanyConversations(
            widget.companyId,
          );
          try {
            final existing = convs.firstWhere(
              (c) => c['enduser_id']?.toString() == widget.enduserId.toString() ||
                     c['id']?.toString() == widget.enduserId.toString(),
            );
            _conversationId = int.tryParse(existing['conversation_id']?.toString() ?? existing['id']?.toString() ?? '0') ?? 0;
          } catch (e) {
            // No conversation found
          }
        }
      }
    }

    if (_conversationId == 0) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    _markCustomerAsAcceptedForCompany();

    try {
      final msgs = await ApiService.getConversationMessages(
        _conversationId,
        senderType: widget.senderType,
      );
      if (mounted) {
        setState(() {
          for (var m in msgs) {
            if (m is Map) {
              final idStr = m['id']?.toString() ?? '';
              if (_localImageCache.containsKey(idStr)) {
                m['local_file_path'] ??= _localImageCache[idStr];
              }
              if (_localAudioCache.containsKey(idStr)) {
                m['local_audio_path'] ??= _localAudioCache[idStr];
              }
            }
          }
          // If the latest message from server has no image_url yet, link the most recently sent local photo
          if (msgs.isNotEmpty && _localImageCache.isNotEmpty) {
            final lastMsg = msgs.last;
            if (lastMsg is Map && lastMsg['sender_type'] == widget.senderType) {
              final hasImg = lastMsg['image_url'] != null || lastMsg['image'] != null || lastMsg['local_file_path'] != null;
              if (!hasImg) {
                lastMsg['local_file_path'] = _localImageCache.values.last;
              }
            }
          }

          final pending = _messages.where((m) =>
            m is Map && (m['status'] == 'sending' || m['status'] == 'failed')
          ).toList();
          _messages = [...msgs, ...pending];
          _isLoading = false;
        });
        if (!isPolling) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _scrollController.hasClients) {
              _scrollController.jumpTo(0.0);
            }
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  DateTime? _recordStartTime;

  List<double> get _compressedAmplitudes {
    if (_recordedAmplitudes.isEmpty) return [];
    if (_recordedAmplitudes.length <= 40) {
      return _recordedAmplitudes.map((e) => double.parse(e.toStringAsFixed(2))).toList();
    }
    final List<double> result = [];
    final step = _recordedAmplitudes.length / 40;
    for (int i = 0; i < 40; i++) {
      final idx = (i * step).floor().clamp(0, _recordedAmplitudes.length - 1);
      result.add(double.parse(_recordedAmplitudes[idx].toStringAsFixed(2)));
    }
    return result;
  }

  Future<void> _startRecording() async {
    try {
      if (await _audioRecorder.hasPermission()) {
        HapticFeedback.vibrate();
        HapticFeedback.heavyImpact();
        SystemSound.play(SystemSoundType.click);

        final dir = await getApplicationDocumentsDirectory();
        final path =
            '${dir.path}/audio_${DateTime.now().millisecondsSinceEpoch}.m4a';
        await _audioRecorder.start(const RecordConfig(), path: path);

        _amplitudeSubscription?.cancel();
        _recordedAmplitudes.clear();
        _recordStartTime = DateTime.now();
        double smoothedAmp = 0.1;
        _amplitudeSubscription = _audioRecorder
            .onAmplitudeChanged(const Duration(milliseconds: 50))
            .listen((amp) {
              if (mounted) {
                double raw = (amp.current + 45) / 45;
                if (raw.isNaN || raw.isInfinite || raw < 0.08) {
                  raw = 0.08;
                }
                raw = raw.clamp(0.08, 1.0);
                smoothedAmp = (smoothedAmp * 0.3) + (raw * 0.7);
                setState(() {
                  _recordedAmplitudes.add(smoothedAmp);
                });
              }
            });

        _recordDurationSeconds = 0;
        _dragOffset = 0.0;
        _recordTimer?.cancel();
        _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
          if (mounted) {
            setState(() {
              _recordDurationSeconds++;
            });
          }
        });

        setState(() {
          _isRecording = true;
          _isRecordingLocked = false;
          _previewAudioPath = null;
          _dragOffset = 0.0;
        });
      }
    } catch (e) {
      debugPrint("Error starting record: $e");
    }
  }

  Future<void> _stopRecording({bool cancel = false, bool sendDirectly = false}) async {
    try {
      final path = await _audioRecorder.stop();
      _amplitudeSubscription?.cancel();
      _recordTimer?.cancel();

      final durationMs = _recordStartTime != null
          ? DateTime.now().difference(_recordStartTime!).inMilliseconds
          : (_recordDurationSeconds * 1000);
      final int durationSeconds = (durationMs / 1000).ceil().clamp(1, 9999);
      final waveforms = List<double>.from(_compressedAmplitudes);

      setState(() {
        _isRecording = false;
        _isRecordingLocked = false;
        _dragOffset = 0.0;
      });

      if (cancel) {
        HapticFeedback.vibrate();
        HapticFeedback.mediumImpact();
        if (path != null) {
          final file = File(path);
          if (await file.exists()) {
            await file.delete();
          }
        }
        setState(() {
          _previewAudioPath = null;
        });
      } else if (path != null) {
        // WhatsApp behavior: If tap was too short (< 800ms), cancel and show guidance
        if (durationMs < 800 && sendDirectly) {
          HapticFeedback.selectionClick();
          final file = File(path);
          if (await file.exists()) {
            await file.delete();
          }
          setState(() {
            _showMicAlert = true;
          });
          Future.delayed(const Duration(seconds: 2), () {
            if (mounted) setState(() => _showMicAlert = false);
          });
          return;
        }

        HapticFeedback.vibrate();
        HapticFeedback.mediumImpact();
        SystemSound.play(SystemSoundType.click);

        if (sendDirectly) {
          await _sendMessage(
            audioFilePath: path,
            audioDuration: durationSeconds,
            audioWaveforms: waveforms,
          );
        } else {
          setState(() {
            _previewAudioPath = path;
            _recordDurationSeconds = durationSeconds;
          });
        }
      }
    } catch (e) {
      debugPrint("Error stopping record: $e");
      setState(() => _isRecording = false);
    }
  }

  Future<void> _pickImage() async {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Send Photo',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Take a new photo or choose from your library',
                style: TextStyle(
                  fontSize: 13,
                  color: Color(0xFF64748B),
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: _buildMediaOptionCard(
                      icon: Icons.camera_alt_rounded,
                      title: 'Camera',
                      subtitle: 'Take a photo',
                      onTap: () {
                        Navigator.pop(ctx);
                        _pickAndSendImage(ImageSource.camera);
                      },
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: _buildMediaOptionCard(
                      icon: Icons.photo_library_rounded,
                      title: 'Gallery',
                      subtitle: 'Choose existing',
                      onTap: () {
                        Navigator.pop(ctx);
                        _pickAndSendImage(ImageSource.gallery);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    backgroundColor: const Color(0xFFF1F5F9),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: Color(0xFFE2E8F0), width: 1.2),
                    ),
                  ),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF475569),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMediaOptionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: const Color(0xFFE0F2FE),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFBAE6FD), width: 1.2),
              ),
              child: Icon(icon, color: const Color(0xFF0284C7), size: 26),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0F172A),
                letterSpacing: -0.2,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Color(0xFF64748B),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndSendImage(ImageSource source) async {
    try {
      final ImagePicker picker = ImagePicker();
      if (source == ImageSource.gallery) {
        final List<XFile> images = await picker.pickMultiImage(
          imageQuality: 85,
        );
        if (images.isNotEmpty) {
          _showImagePreviewModal(images.map((img) => img.path).toList());
        }
      } else {
        final XFile? image = await picker.pickImage(
          source: ImageSource.camera,
          imageQuality: 85,
        );
        if (image != null) {
          _showImagePreviewModal([image.path]);
        }
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'Could not access camera/gallery.',
          isError: true,
        );
      }
    }
  }

  void _showImagePreviewModal(List<String> initialImagePaths) {
    if (initialImagePaths.isEmpty) return;
    final List<String> imagePaths = List<String>.from(initialImagePaths);
    int selectedIndex = 0;
    final PageController pageController = PageController(initialPage: 0);
    final captionController = TextEditingController();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFFF8FAFC),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(28),
          topRight: Radius.circular(28),
        ),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            void pickMorePhotos() async {
              try {
                final ImagePicker picker = ImagePicker();
                final List<XFile> more = await picker.pickMultiImage(imageQuality: 85);
                if (more.isNotEmpty && modalContext.mounted) {
                  setModalState(() {
                    imagePaths.addAll(more.map((img) => img.path));
                  });
                }
              } catch (_) {}
            }

            void removePhotoAt(int index) {
              setModalState(() {
                imagePaths.removeAt(index);
                if (selectedIndex >= imagePaths.length) {
                  selectedIndex = (imagePaths.length - 1).clamp(0, imagePaths.length);
                }
              });
              if (imagePaths.isEmpty) {
                Navigator.pop(ctx);
              }
            }

            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Drag handle
                    Container(
                      margin: const EdgeInsets.only(top: 12, bottom: 6),
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFCBD5E1),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),

                    // Top Action Bar (Close button, count indicator, Add more button)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          GestureDetector(
                            onTap: () => Navigator.pop(ctx),
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.04),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.close_rounded,
                                color: Color(0xFF0F172A),
                                size: 20,
                              ),
                            ),
                          ),
                          if (imagePaths.length > 1)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE0F2FE),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: const Color(0xFFBAE6FD), width: 1.2),
                              ),
                              child: Text(
                                '${selectedIndex + 1} of ${imagePaths.length}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF0284C7),
                                ),
                              ),
                            ),
                          GestureDetector(
                            onTap: pickMorePhotos,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.04),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  Icon(Icons.add_photo_alternate_rounded, color: Color(0xFF0EA5E9), size: 17),
                                  SizedBox(width: 5),
                                  Text(
                                    'Add',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                    // Main Image Preview (Swipeable PageView)
                    Container(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.of(context).size.height * 0.44,
                      ),
                      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0F172A),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: PageView.builder(
                          controller: pageController,
                          itemCount: imagePaths.length,
                          onPageChanged: (idx) {
                            setModalState(() {
                              selectedIndex = idx;
                            });
                          },
                          itemBuilder: (context, idx) {
                            final p = imagePaths[idx];
                            return (kIsWeb || p.startsWith('blob:') || p.startsWith('http') || p.startsWith('data:'))
                                ? Image.network(
                                    p,
                                    key: ValueKey(p),
                                    fit: BoxFit.contain,
                                    width: double.infinity,
                                    errorBuilder: (ctx, err, stack) => const Center(
                                      child: Icon(Icons.broken_image_rounded, color: Colors.white54, size: 48),
                                    ),
                                  )
                                : Image.file(
                                    File(p),
                                    key: ValueKey(p),
                                    fit: BoxFit.contain,
                                    width: double.infinity,
                                  );
                          },
                        ),
                      ),
                    ),

                    // Thumbnail filmstrip (when multiple images are present)
                    if (imagePaths.length > 1)
                      Container(
                        height: 56,
                        margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: imagePaths.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (context, idx) {
                            final p = imagePaths[idx];
                            final isCur = idx == selectedIndex;
                            return Stack(
                              clipBehavior: Clip.none,
                              children: [
                                GestureDetector(
                                  onTap: () {
                                    setModalState(() {
                                      selectedIndex = idx;
                                    });
                                    pageController.animateToPage(
                                      idx,
                                      duration: const Duration(milliseconds: 250),
                                      curve: Curves.easeInOut,
                                    );
                                  },
                                  child: Container(
                                    width: 54,
                                    height: 54,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: isCur ? const Color(0xFF0EA5E9) : const Color(0xFFCBD5E1),
                                        width: isCur ? 2.2 : 1.2,
                                      ),
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: (kIsWeb || p.startsWith('blob:') || p.startsWith('http') || p.startsWith('data:'))
                                          ? Image.network(
                                              p,
                                              fit: BoxFit.cover,
                                              errorBuilder: (ctx, err, stack) => const Icon(
                                                Icons.broken_image_rounded,
                                                color: Colors.grey,
                                                size: 32,
                                              ),
                                            )
                                          : Image.file(File(p), fit: BoxFit.cover),
                                    ),
                                  ),
                                ),
                                Positioned(
                                  top: -4,
                                  right: -4,
                                  child: GestureDetector(
                                    onTap: () => removePhotoAt(idx),
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: const BoxDecoration(
                                        color: Color(0xFF0F172A),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(Icons.close_rounded, color: Colors.white, size: 11),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),

                    // Caption input & Send button
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 18),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(28),
                                border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.03),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: TextField(
                                controller: captionController,
                                style: const TextStyle(color: Color(0xFF0F172A), fontSize: 14.5),
                                decoration: InputDecoration(
                                  hintText: imagePaths.length > 1
                                      ? 'Add caption for ${imagePaths.length} photos...'
                                      : 'Add a caption...',
                                  hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 14),
                                  border: InputBorder.none,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          GestureDetector(
                            onTap: () {
                              final caption = captionController.text.trim();
                              Navigator.pop(ctx);
                              _sendMultipleImages(
                                imagePaths,
                                caption.isNotEmpty ? caption : null,
                              );
                            },
                            child: Container(
                              width: 50,
                              height: 50,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF0EA5E9).withValues(alpha: 0.35),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.send_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _sendMultipleImages(List<String> paths, String? caption) async {
    if (paths.isEmpty) return;
    for (int i = 0; i < paths.length; i++) {
      final path = paths[i];
      // Attach the caption to the first image
      final text = (i == 0) ? caption : null;
      await _sendMessage(imageFilePath: path, caption: text);
      if (i < paths.length - 1) {
        await Future.delayed(const Duration(milliseconds: 200));
      }
    }
  }

  Future<void> _sendMessage({
    String? audioFilePath,
    String? imageFilePath,
    String? caption,
    int? audioDuration,
    List<double>? audioWaveforms,
  }) async {
    final text = caption ?? _textController.text.trim();
    if (text.isEmpty && audioFilePath == null && imageFilePath == null) return;

    final effCompanyId = _companyId > 0 ? _companyId : widget.companyId;
    final effEndUserId = _enduserId ?? widget.enduserId;
    final effExecutiveId = _executiveId ?? widget.executiveId;

    if ((effCompanyId == 0 && _conversationId == 0) ||
        ((effEndUserId == null || effEndUserId == 0) &&
            (effExecutiveId == null || effExecutiveId == 0) && _conversationId == 0)) {
      if (mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'Unable to send message: Invalid recipient or store ID.',
          isError: true,
        );
      }
      return;
    }

    if (audioFilePath == null && imageFilePath == null) {
      _textController.clear();
    }

    String textToSend = text;
    if (_replyingToMessage != null) {
      final replyId = _replyingToMessage!['id'] ?? _replyingToMessage!['temp_id'] ?? 0;
      final replySender = _getReplySenderName(_replyingToMessage);
      final replyPreview = _getReplyPreviewText(_replyingToMessage).replaceAll('|', ' ');
      final replyTag = '[reply:$replyId|$replySender|$replyPreview]';
      textToSend = text.isNotEmpty ? '$replyTag\n$text' : replyTag;
      setState(() => _replyingToMessage = null);
    }

    final durationToUse = audioDuration ?? (audioFilePath != null ? _recordDurationSeconds.clamp(1, 9999) : null);
    final waveformsToUse = audioWaveforms ?? (audioFilePath != null ? _compressedAmplitudes : null);

    // 1. Instantly create and display optimistic message in chat
    final tempId = DateTime.now().millisecondsSinceEpoch;
    final optimisticMsg = <String, dynamic>{
      'id': tempId,
      'temp_id': tempId,
      'sender_type': widget.senderType,
      'text_content': textToSend.isNotEmpty ? textToSend : '',
      'local_file_path': imageFilePath,
      'local_audio_path': audioFilePath,
      'audio_url': null,
      'image_url': null,
      'duration': durationToUse,
      'waveform': waveformsToUse != null ? jsonEncode(waveformsToUse) : null,
      'timestamp': DateTime.now().toIso8601String(),
      'status': 'sending',
      'is_read': false,
    };

    if (imageFilePath != null) {
      _localImageCache[tempId.toString()] = imageFilePath;
    }
    if (audioFilePath != null) {
      _localAudioCache[tempId.toString()] = audioFilePath;
    }

    setState(() {
      _messages.add(optimisticMsg);
    });

    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0.0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }

    try {
      final newConvId = await ApiService.sendChatMessage(
        companyId: effCompanyId,
        enduserId: effEndUserId,
        executiveId: effExecutiveId,
        supplierUserId: _supplierUserId,
        senderType: widget.senderType,
        conversationId: _conversationId > 0 ? _conversationId : null,
        textContent: textToSend.isNotEmpty ? textToSend : null,
        audioFilePath: audioFilePath,
        imageFilePath: imageFilePath,
        duration: durationToUse,
        waveform: waveformsToUse != null ? jsonEncode(waveformsToUse) : null,
      );

      if (newConvId != null && newConvId > 0) {
        _conversationId = newConvId;
      }
      _markCustomerAsAcceptedForCompany();

      // Mark local optimistic message as successfully sent
      if (mounted) {
        setState(() {
          final idx = _messages.indexWhere((m) => m is Map && (m['id'] == tempId || m['temp_id'] == tempId));
          if (idx != -1) {
            _messages[idx]['status'] = 'sent';
          }
        });
      }
      await _loadMessages(isPolling: true);
    } catch (e) {
      if (mounted) {
        setState(() {
          final idx = _messages.indexWhere((m) => m is Map && (m['id'] == tempId || m['temp_id'] == tempId));
          if (idx != -1) {
            _messages[idx]['status'] = 'failed';
          }
        });

        final errText = e.toString().replaceAll('Exception: ', '');
        CustomSnackBar.show(
          context: context,
          message: 'Failed to send message: $errText',
          isError: true,
        );
      }
    }
  }

  Future<void> _retryMessage(dynamic msg) async {
    final tempId = msg['id'] ?? msg['temp_id'];
    setState(() {
      final idx = _messages.indexWhere((m) => m is Map && (m['id'] == tempId || m['temp_id'] == tempId));
      if (idx != -1) {
        _messages[idx]['status'] = 'sending';
      }
    });

    try {
      final text = msg['text_content']?.toString();
      final audioFilePath = msg['local_audio_path']?.toString();
      final imageFilePath = msg['local_file_path']?.toString();

      final effCompanyId = _companyId > 0 ? _companyId : widget.companyId;
      final effEndUserId = _enduserId ?? widget.enduserId;
      final effExecutiveId = _executiveId ?? widget.executiveId;

      final newConvId = await ApiService.sendChatMessage(
        companyId: effCompanyId,
        enduserId: effEndUserId,
        executiveId: effExecutiveId,
        supplierUserId: _supplierUserId,
        senderType: widget.senderType,
        conversationId: _conversationId > 0 ? _conversationId : null,
        textContent: (text != null && text.isNotEmpty) ? text : null,
        audioFilePath: audioFilePath,
        imageFilePath: imageFilePath,
        duration: msg['duration'],
        waveform: msg['waveform'] is String ? msg['waveform'] : (msg['waveform'] != null ? jsonEncode(msg['waveform']) : null),
      );

      if (newConvId != null && newConvId > 0) {
        _conversationId = newConvId;
      }

      if (mounted) {
        setState(() {
          final idx = _messages.indexWhere((m) => m is Map && (m['id'] == tempId || m['temp_id'] == tempId));
          if (idx != -1) {
            _messages[idx]['status'] = 'sent';
          }
        });
      }
      await _loadMessages(isPolling: true);
    } catch (e) {
      if (mounted) {
        setState(() {
          final idx = _messages.indexWhere((m) => m is Map && (m['id'] == tempId || m['temp_id'] == tempId));
          if (idx != -1) {
            _messages[idx]['status'] = 'failed';
          }
        });
      }
    }
  }

  void _showFullScreenImage(
    BuildContext context, {
    String? imageUrl,
    String? localFilePath,
    List<dynamic>? allImages,
    int initialIndex = 0,
  }) {
    final List<Map<String, String?>> imageItems = [];
    if (allImages != null && allImages.isNotEmpty) {
      for (var m in allImages) {
        imageItems.add({
          'imageUrl': _extractImageUrl(m),
          'localPath': _extractLocalPath(m),
          'caption': m['text_content']?.toString(),
        });
      }
    } else {
      imageItems.add({
        'imageUrl': (imageUrl != null && imageUrl.isNotEmpty) ? _getMediaUrl(imageUrl) : null,
        'localPath': localFilePath,
        'caption': null,
      });
    }

    int currentIndex = initialIndex.clamp(0, (imageItems.length - 1).clamp(0, 9999));
    final PageController pageController = PageController(initialPage: currentIndex);

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StatefulBuilder(
          builder: (ctx, setViewerState) {
            final curItem = imageItems[currentIndex];
            final curUrl = curItem['imageUrl'];
            final curPath = curItem['localPath'];

            return Scaffold(
              backgroundColor: Colors.black,
              appBar: AppBar(
                backgroundColor: Colors.black.withOpacity(0.85),
                elevation: 0,
                leading: IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.white, size: 24),
                  onPressed: () => Navigator.pop(ctx),
                ),
                title: imageItems.length > 1
                    ? Text(
                        '${currentIndex + 1} of ${imageItems.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : null,
                centerTitle: true,
                actions: [
                  IconButton(
                    icon: const Icon(Icons.download_rounded, color: Colors.white, size: 24),
                    tooltip: 'Download / Save to Device',
                    onPressed: () => _downloadOrShareImage(
                      ctx,
                      fullUrl: curUrl,
                      localPath: curPath,
                    ),
                  ),
                ],
              ),
              body: Stack(
                children: [
                  PageView.builder(
                    controller: pageController,
                    itemCount: imageItems.length,
                    onPageChanged: (idx) {
                      setViewerState(() {
                        currentIndex = idx;
                      });
                    },
                    itemBuilder: (context, idx) {
                      final item = imageItems[idx];
                      final fullUrl = item['imageUrl'];
                      final localPath = item['localPath'];

                      return Center(
                        child: InteractiveViewer(
                          panEnabled: true,
                          minScale: 0.8,
                          maxScale: 4.0,
                          child: localPath != null
                              ? ((kIsWeb || localPath.startsWith('blob:') || localPath.startsWith('http') || localPath.startsWith('data:'))
                                  ? Image.network(
                                      localPath,
                                      fit: BoxFit.contain,
                                      errorBuilder: (ctx, err, stack) => const Center(
                                        child: Icon(Icons.broken_image_rounded, color: Colors.white54, size: 48),
                                      ),
                                    )
                                  : Image.file(File(localPath), fit: BoxFit.contain))
                              : (fullUrl != null
                                  ? Image.network(
                                      fullUrl,
                                      fit: BoxFit.contain,
                                      loadingBuilder: (c, child, progress) {
                                        if (progress == null) return child;
                                        return const Center(
                                          child: CircularProgressIndicator(color: Color(0xFF0EA5E9)),
                                        );
                                      },
                                      errorBuilder: (c, _, __) => const Center(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.broken_image_rounded, color: Colors.white54, size: 48),
                                            SizedBox(height: 8),
                                            Text('Could not load image', style: TextStyle(color: Colors.white70)),
                                          ],
                                        ),
                                      ),
                                    )
                                  : const SizedBox.shrink()),
                        ),
                      );
                    },
                  ),
                  if (imageItems.length > 1)
                    Positioned(
                      bottom: 24,
                      left: 0,
                      right: 0,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(
                          imageItems.length,
                          (i) => AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            width: i == currentIndex ? 18 : 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: i == currentIndex ? const Color(0xFF0EA5E9) : Colors.white.withOpacity(0.4),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _downloadOrShareImage(BuildContext context, {String? fullUrl, String? localPath}) async {
    try {
      CustomSnackBar.info(context, 'Preparing photo...', duration: const Duration(seconds: 1));

      String filePathToShare = localPath ?? '';
      if (filePathToShare.isEmpty && fullUrl != null) {
        final response = await http.get(Uri.parse(fullUrl));
        if (response.statusCode == 200) {
          final tempDir = await getTemporaryDirectory();
          final file = File('${tempDir.path}/photo_${DateTime.now().millisecondsSinceEpoch}.jpg');
          await file.writeAsBytes(response.bodyBytes);
          filePathToShare = file.path;
        }
      }

      if (filePathToShare.isNotEmpty) {
        await Share.shareXFiles([XFile(filePathToShare)], text: 'Image from Chat');
      } else {
        throw Exception('Could not access image file');
      }
    } catch (e) {
      if (context.mounted) {
        CustomSnackBar.error(context, 'Error saving photo: $e');
      }
    }
  }

  void _playAudio(String url, {int? durationSeconds}) async {
    if (_currentlyPlayingUrl == url) {
      await _audioPlayer.stop();
      setState(() {
        _currentlyPlayingUrl = null;
        _playbackProgress = 0.0;
      });
    } else {
      final baseUrl = ApiService.baseUrl.replaceAll('/api', '');
      final fullUrl = url.startsWith('http') ? url : '$baseUrl$url';

      _posSub?.cancel();
      _durSub?.cancel();

      if (durationSeconds != null && durationSeconds > 0) {
        _currentlyPlayingDuration = Duration(seconds: durationSeconds);
      } else {
        _currentlyPlayingDuration = null;
      }

      await _audioPlayer.play(UrlSource(fullUrl));
      setState(() {
        _currentlyPlayingUrl = url;
        _playbackProgress = 0.0;
      });

      _durSub = _audioPlayer.onDurationChanged.listen((d) {
        if (mounted) setState(() => _currentlyPlayingDuration = d);
      });

      _posSub = _audioPlayer.onPositionChanged.listen((p) {
        if (mounted &&
            _currentlyPlayingDuration != null &&
            _currentlyPlayingDuration!.inMilliseconds > 0) {
          setState(
            () => _playbackProgress =
                p.inMilliseconds / _currentlyPlayingDuration!.inMilliseconds,
          );
        }
      });

      _audioPlayer.onPlayerComplete.listen((event) {
        if (mounted) {
          setState(() {
            _currentlyPlayingUrl = null;
            _playbackProgress = 0.0;
          });
        }
      });
    }
  }

  void _playAudioLocal(String path, {int? durationSeconds}) async {
    if (_currentlyPlayingUrl == path) {
      await _audioPlayer.stop();
      setState(() {
        _currentlyPlayingUrl = null;
        _playbackProgress = 0.0;
      });
    } else {
      _posSub?.cancel();
      _durSub?.cancel();

      if (durationSeconds != null && durationSeconds > 0) {
        _currentlyPlayingDuration = Duration(seconds: durationSeconds);
      } else {
        _currentlyPlayingDuration = null;
      }

      await _audioPlayer.play(DeviceFileSource(path));
      setState(() {
        _currentlyPlayingUrl = path;
        _playbackProgress = 0.0;
      });

      _durSub = _audioPlayer.onDurationChanged.listen((d) {
        if (mounted) setState(() => _currentlyPlayingDuration = d);
      });

      _posSub = _audioPlayer.onPositionChanged.listen((p) {
        if (mounted &&
            _currentlyPlayingDuration != null &&
            _currentlyPlayingDuration!.inMilliseconds > 0) {
          setState(
            () => _playbackProgress =
                p.inMilliseconds / _currentlyPlayingDuration!.inMilliseconds,
          );
        }
      });

      _audioPlayer.onPlayerComplete.listen((event) {
        if (mounted) {
          setState(() {
            _currentlyPlayingUrl = null;
            _playbackProgress = 0.0;
          });
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: CompanyGlassTokens.canvasBg,
        body: CompanyGlassScaffoldBackground(
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                // Floating Liquid Glass Chat Header with Avatar, Scrolling Name & Coin Pill
                Padding(
                  padding: EdgeInsets.fromLTRB(14, topInset + 8, 14, 6),
                  child: GlassCard(
                    borderRadius: 26,
                    padding: const EdgeInsets.fromLTRB(8, 8, 10, 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const GlassBackButton(),
                        const SizedBox(width: 8),
                        Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: (widget.senderType == 'enduser' &&
                                    !_isExecutive &&
                                    (_companyId > 0 || widget.companyId > 0))
                                ? () {
                                    HapticFeedback.lightImpact();
                                    Navigator.of(context).push(
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            CompanyStoreProfileScreen(
                                          companyId: _companyId > 0
                                              ? _companyId
                                              : widget.companyId,
                                          companyName: widget.titleName,
                                          companyPhone: _contactPhone ??
                                              widget.targetPhone,
                                          companyLogoUrl: _contactAvatarUrl,
                                        ),
                                      ),
                                    );
                                  }
                                : (_isDirectSupplierConversation &&
                                        widget.senderType == 'company')
                                    ? _openDirectSupplierProfile
                                    : null,
                            child: Row(
                              children: [
                                (_isDirectSupplierConversation &&
                                        widget.senderType == 'company' &&
                                        _effectiveSupplierIdentifier > 0 &&
                                        (_contactAvatarUrl ?? '').isNotEmpty)
                                    ? Hero(
                                        tag:
                                            'supplier-photo-$_effectiveSupplierIdentifier',
                                        child: GlassAvatarCircle(
                                          name: widget.titleName,
                                          imageUrl: _contactAvatarUrl,
                                          size: 42,
                                          fontSize: 15,
                                        ),
                                      )
                                    : GlassAvatarCircle(
                                        name: widget.titleName,
                                        imageUrl: _contactAvatarUrl,
                                        size: 42,
                                        fontSize: 15,
                                      ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      (_isDirectSupplierConversation &&
                                              widget.senderType == 'company' &&
                                              _effectiveSupplierIdentifier > 0)
                                          ? Hero(
                                              tag:
                                                  'supplier-title-$_effectiveSupplierIdentifier',
                                              child: Material(
                                                type: MaterialType.transparency,
                                                child: ScrollingMarqueeText(
                                                  text: widget.titleName,
                                                  style: CompanyGlassTokens
                                                      .textStyle(
                                                    size: 17.5,
                                                    weight: FontWeight.w800,
                                                    letterSpacing: -0.35,
                                                  ),
                                                ),
                                              ),
                                            )
                                          : ScrollingMarqueeText(
                                              text: widget.titleName,
                                              style:
                                                  CompanyGlassTokens.textStyle(
                                                size: 17.5,
                                                weight: FontWeight.w800,
                                                letterSpacing: -0.35,
                                              ),
                                            ),
                                      const SizedBox(height: 3),
                                      if (_isOtherTyping)
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              width: 6,
                                              height: 6,
                                              margin: const EdgeInsets.only(
                                                right: 5,
                                              ),
                                              decoration: const BoxDecoration(
                                                color: CompanyGlassTokens.blue,
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                            Text(
                                              'typing...',
                                              style:
                                                  CompanyGlassTokens.textStyle(
                                                size: 11.5,
                                                weight: FontWeight.w600,
                                                color: CompanyGlassTokens.blue,
                                              ),
                                            ),
                                          ],
                                        )
                                      else if (_isDirectSupplierConversation)
                                        Text(
                                          _connectionStatus == 'accepted'
                                              ? (widget.senderType == 'company'
                                                  ? 'Connected · Tap for profile'
                                                  : 'Connected Company')
                                              : (_connectionStatus == 'pending'
                                                  ? 'Connection Request Pending'
                                                  : (_connectionStatus == 'disconnected'
                                                      ? 'Disconnected'
                                                      : 'Supplier Chat')),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: CompanyGlassTokens.textStyle(
                                            size: 11.5,
                                            weight: FontWeight.w600,
                                            color: _connectionStatus == 'accepted'
                                                ? CompanyGlassTokens.green
                                                : CompanyGlassTokens.muted,
                                          ),
                                        )
                                      else if (widget.senderType == 'enduser' ||
                                          widget.senderType == 'company')
                                        GestureDetector(
                                          onTap: widget.senderType == 'company'
                                              ? _showCompanyWalletSheet
                                              : _showWalletSheet,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: CompanyGlassTokens.softBlue,
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Container(
                                                  width: 15,
                                                  height: 15,
                                                  alignment: Alignment.center,
                                                  decoration:
                                                      const BoxDecoration(
                                                    color:
                                                        CompanyGlassTokens.blue,
                                                    shape: BoxShape.circle,
                                                  ),
                                                  child: Text(
                                                    'T',
                                                    style: CompanyGlassTokens
                                                        .textStyle(
                                                      size: 8.5,
                                                      weight: FontWeight.w800,
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 5),
                                                Text(
                                                  '${formatInr(_coinsBalance.toDouble()).replaceFirst('₹', '')} tokens',
                                                  style: CompanyGlassTokens
                                                      .textStyle(
                                                    size: 11,
                                                    weight: FontWeight.w700,
                                                    color:
                                                        CompanyGlassTokens.blue,
                                                  ),
                                                ),
                                                const SizedBox(width: 2),
                                                const Icon(
                                                  Icons.chevron_right_rounded,
                                                  size: 13,
                                                  color:
                                                      CompanyGlassTokens.blue,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (_isCompanyToExecChat && !widget.isReadOnly) ...[
                          GestureDetector(
                            onTap: _openSupplierCatalogSheet,
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.9),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x16141E3C),
                                    blurRadius: 10,
                                    offset: Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.storefront_outlined,
                                color: CompanyGlassTokens.blue,
                                size: 20,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        GestureDetector(
                          onTap: _callContact,
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: const BoxDecoration(
                              color: CompanyGlassTokens.blue,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.call_outlined,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: Stack(
                    children: [
                    Positioned.fill(
                      child: _isLoading
                          ? const Center(
                              child: CircularProgressIndicator(
                                color: Color(0xFF0EA5E9),
                              ),
                            )
                          : Builder(
                              builder: (context) {
                                final displayItems = _buildDisplayItems();
                                final totalCount = displayItems.length + (_isOtherTyping ? 1 : 0);
                                final hasPendingReqBubble = _messages.any((m) {
                                  final txt = (m['text_content'] ?? '').toString();
                                  final st = (m['order_status'] ?? 'pending').toString();
                                  return txt.startsWith('[SUPPLIER_CONNECTION_REQUEST]') &&
                                      st == 'pending';
                                });
                                final showFallbackPendingBanner =
                                    _isDirectSupplierConversation &&
                                    widget.senderType == 'supplier' &&
                                    _connectionStatus == 'pending' &&
                                    !hasPendingReqBubble;

                                final Widget listOrEmpty = (displayItems.isEmpty && !_isOtherTyping)
                                    ? (showFallbackPendingBanner
                                        ? const SizedBox.shrink()
                                        : Align(
                                            alignment: Alignment.topCenter,
                                            child: SingleChildScrollView(
                                              physics: const AlwaysScrollableScrollPhysics(),
                                              padding: const EdgeInsets.fromLTRB(16, 20, 16, 95),
                                              child: Container(
                                                width: double.infinity,
                                                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                                                decoration: BoxDecoration(
                                                  color: Colors.white,
                                                  borderRadius: BorderRadius.circular(20),
                                                  border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
                                                  boxShadow: [
                                                    BoxShadow(
                                                      color: Colors.black.withValues(alpha: 0.04),
                                                      blurRadius: 12,
                                                      offset: const Offset(0, 4),
                                                    ),
                                                  ],
                                                ),
                                                child: Column(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    Container(
                                                      padding: const EdgeInsets.all(14),
                                                      decoration: const BoxDecoration(
                                                        color: Color(0xFFE0F2FE),
                                                        shape: BoxShape.circle,
                                                      ),
                                                      child: const Icon(
                                                        Icons.mark_chat_unread_rounded,
                                                        size: 32,
                                                        color: Color(0xFF0284C7),
                                                      ),
                                                    ),
                                                    const SizedBox(height: 14),
                                                    const Text(
                                                      'No Messages Yet',
                                                      style: TextStyle(
                                                        fontSize: 17,
                                                        fontWeight: FontWeight.w900,
                                                        color: Color(0xFF0F172A),
                                                        letterSpacing: -0.3,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 6),
                                                    Text(
                                                      'This is the beginning of your chat with ${widget.titleName}.\nType a message below to start.',
                                                      textAlign: TextAlign.center,
                                                      style: const TextStyle(
                                                        fontSize: 13,
                                                        fontWeight: FontWeight.w500,
                                                        color: Color(0xFF64748B),
                                                        height: 1.4,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ))
                                    : ListView.builder(
                                        controller: _scrollController,
                                        reverse: true,
                                        padding: EdgeInsets.only(
                                          left: 14,
                                          right: 14,
                                          top: 16,
                                          bottom: widget.isReadOnly ? 16 : 95,
                                        ),
                                        itemCount: totalCount,
                                        itemBuilder: (context, index) {
                                          if (_isOtherTyping && index == 0) {
                                            return _buildTypingIndicatorBubble();
                                          }
                                          final adjustedIndex = _isOtherTyping ? index - 1 : index;
                                          final item = displayItems.reversed.toList()[adjustedIndex];
                                          final isMe = item['sender_type'] == widget.senderType;
                                          if (item is Map && item['is_grouped_images'] == true) {
                                            final rawFirst = (item['messages'] as List).first;
                                            return _wrapSwipeToReply(
                                              child: _buildGroupedImagesBubble(item, isMe),
                                              message: rawFirst,
                                              isMe: isMe,
                                            );
                                          }
                                          return _wrapSwipeToReply(
                                            child: _buildMessageBubble(item, isMe),
                                            message: item,
                                            isMe: isMe,
                                          );
                                        },
                                      );

                                if (!showFallbackPendingBanner) {
                                  return listOrEmpty;
                                }

                                return Column(
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                                      child: Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(16),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(20),
                                          border: Border.all(
                                            color: CompanyGlassTokens.divider,
                                          ),
                                          boxShadow: [
                                            BoxShadow(
                                              color: Colors.black.withValues(alpha: 0.04),
                                              blurRadius: 12,
                                              offset: const Offset(0, 4),
                                            ),
                                          ],
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Row(
                                              children: [
                                                Container(
                                                  width: 38,
                                                  height: 38,
                                                  decoration: const BoxDecoration(
                                                    color: CompanyGlassTokens.softBlue,
                                                    shape: BoxShape.circle,
                                                  ),
                                                  child: const Icon(
                                                    Icons.handshake_rounded,
                                                    color: CompanyGlassTokens.blue,
                                                    size: 20,
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Text(
                                                        'Connection Request',
                                                        style: CompanyGlassTokens.textStyle(
                                                          size: 15,
                                                          weight: FontWeight.w800,
                                                        ),
                                                      ),
                                                      Text(
                                                        '${widget.titleName} wants to connect and import your catalog.',
                                                        style: CompanyGlassTokens.textStyle(
                                                          size: 12.5,
                                                          color: CompanyGlassTokens.muted,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 14),
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: GestureDetector(
                                                    onTap: () => _respondToConnectionRequest('decline'),
                                                    child: Container(
                                                      height: 40,
                                                      decoration: BoxDecoration(
                                                        color: CompanyGlassTokens.redSoft,
                                                        borderRadius: BorderRadius.circular(999),
                                                      ),
                                                      alignment: Alignment.center,
                                                      child: Text(
                                                        'Decline',
                                                        style: CompanyGlassTokens.textStyle(
                                                          size: 13.5,
                                                          weight: FontWeight.w700,
                                                          color: CompanyGlassTokens.red,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: GestureDetector(
                                                    onTap: () => _respondToConnectionRequest('accept'),
                                                    child: Container(
                                                      height: 40,
                                                      decoration: BoxDecoration(
                                                        color: CompanyGlassTokens.green,
                                                        borderRadius: BorderRadius.circular(999),
                                                      ),
                                                      alignment: Alignment.center,
                                                      child: Text(
                                                        'Accept',
                                                        style: CompanyGlassTokens.textStyle(
                                                          size: 13.5,
                                                          weight: FontWeight.w800,
                                                          color: Colors.white,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    Expanded(child: listOrEmpty),
                                  ],
                                );
                              },
                            ),
                    ),
                    if (!widget.isReadOnly)
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            _buildMessageInput(),
                          if (!widget.isReadOnly && _showMicAlert)
                            Positioned(
                              right: 16,
                              bottom: 80,
                              child: AnimatedOpacity(
                                opacity: _showMicAlert ? 1.0 : 0.0,
                                duration: const Duration(milliseconds: 200),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(
                                      0xFF1E293B,
                                    ).withOpacity(0.9),
                                    borderRadius: BorderRadius.circular(12),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withOpacity(0.1),
                                        blurRadius: 8,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.mic_none_rounded,
                                        color: Colors.white,
                                        size: 16,
                                      ),
                                      SizedBox(width: 8),
                                      Text(
                                        'Hold to record, release to send',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (_showScrollToBottom)
                      Positioned(
                        bottom: 95,
                        right: 16,
                        child: FloatingActionButton(
                          mini: true,
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF0284C7),
                          elevation: 4,
                          onPressed: () {
                            _scrollController.animateTo(
                              0.0,
                              curve: Curves.easeOut,
                              duration: const Duration(milliseconds: 300),
                            );
                          },
                          child: const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 28,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

  Widget _buildTimeRow(dynamic msg, bool isMe, bool isOrder, bool hasAudio, {bool forceWhiteText = false}) {
    final status = msg['status']?.toString() ?? 'sent';
    final isSending = status == 'sending';
    final isFailed = status == 'failed';
    final bool useWhiteText = forceWhiteText || (isMe && !isOrder);
    final textColor = useWhiteText
        ? Colors.white.withValues(alpha: 0.88)
        : CompanyGlassTokens.muted;

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (hasAudio && msg['duration'] != null)
          Padding(
            padding: const EdgeInsets.only(right: 6.0),
            child: Text(
              _formatDuration(msg['duration']),
              style: TextStyle(
                fontSize: 10.5,
                color: textColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        Text(
          _formatTime(msg['timestamp']),
          style: TextStyle(
            fontSize: 10.5,
            color: textColor,
            fontWeight: FontWeight.w500,
          ),
        ),
        if (isMe) ...[
          const SizedBox(width: 4),
          if (isSending)
            SizedBox(
              width: 11,
              height: 11,
              child: CircularProgressIndicator(
                strokeWidth: 1.4,
                valueColor: AlwaysStoppedAnimation<Color>(
                  useWhiteText ? Colors.white : CompanyGlassTokens.blue,
                ),
              ),
            )
          else if (isFailed)
            GestureDetector(
              onTap: () => _retryMessage(msg),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.refresh_rounded,
                    size: 14,
                    color: Colors.redAccent,
                  ),
                  SizedBox(width: 2),
                  Text(
                    'Retry',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.redAccent,
                    ),
                  ),
                ],
              ),
            )
          else ...[
            Icon(
              msg['is_read'] == true
                  ? Icons.done_all_rounded
                  : Icons.check_rounded,
              size: 14,
              color: useWhiteText
                  ? Colors.white.withValues(alpha: 0.92)
                  : (msg['is_read'] == true
                      ? CompanyGlassTokens.blue
                      : CompanyGlassTokens.subtle),
            ),
            if (msg['is_read'] == true) ...[
              const SizedBox(width: 4),
              Text(
                'Seen',
                style: TextStyle(
                  fontSize: 10,
                  color: useWhiteText
                      ? Colors.white.withValues(alpha: 0.92)
                      : CompanyGlassTokens.blue,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ],
        ],
      ],
    );
  }

  String? _extractImageUrl(dynamic msg) {
    if (msg == null) return null;
    final rawImageUrl = msg['image_url']?.toString() ??
        msg['image']?.toString() ??
        msg['image_file']?.toString() ??
        msg['photo']?.toString() ??
        msg['media_url']?.toString() ??
        msg['file']?.toString();
    if (rawImageUrl != null && rawImageUrl.trim().isNotEmpty) {
      return _getMediaUrl(rawImageUrl.trim());
    }
    return null;
  }

  String? _extractLocalPath(dynamic msg) {
    if (msg == null) return null;
    final path = msg['local_file_path']?.toString();
    if (path != null && path.trim().isNotEmpty) {
      return path.trim();
    }
    return null;
  }

  DateTime? _tryParseTime(dynamic timestamp) {
    if (timestamp == null) return null;
    try {
      return DateTime.parse(timestamp.toString());
    } catch (_) {
      return null;
    }
  }

  bool _isImageMessage(dynamic msg) {
    if (msg == null) return false;
    final imageUrl = _extractImageUrl(msg);
    final localPath = _extractLocalPath(msg);
    final hasImage = (imageUrl != null && imageUrl.isNotEmpty) || (localPath != null && localPath.isNotEmpty);
    if (!hasImage) return false;

    final textContent = msg['text_content']?.toString() ?? '';
    final isOrder = _isOrderMessage(textContent);
    final isBill = _isBillMessage(textContent);
    final hasAudio = (msg['audio_url'] != null && msg['audio_url'].toString().isNotEmpty) ||
        (msg['local_audio_path'] != null && msg['local_audio_path'].toString().isNotEmpty);

    return !isOrder && !isBill && !hasAudio;
  }

  List<dynamic> _buildDisplayItems() {
    final List<dynamic> items = [];
    final bool isCustomerChat = widget.senderType == 'enduser' || widget.senderType == 'company';
    final now = DateTime.now();
    int i = 0;
    while (i < _messages.length) {
      final msg = _messages[i];

      // 24-Hour total self-destruction filter for customer chats (hide all messages older than 24h including order receipts)
      if (isCustomerChat) {
        final ts = _tryParseTime(msg['timestamp']);
        if (ts != null && now.difference(ts).inHours >= 24) {
          i++;
          continue;
        }
      }

      // Settle multiple status messages into ONE single card:
      // If this status event is superseded by a newer status event for the same order, skip it.
      if (_isSupersededStatusEvent(i)) {
        i++;
        continue;
      }

      if (_isImageMessage(msg)) {
        final List<dynamic> group = [msg];
        int j = i + 1;
        final sender = msg['sender_type'];

        while (j < _messages.length) {
          final nextMsg = _messages[j];
          if (_isImageMessage(nextMsg) && nextMsg['sender_type'] == sender) {
            DateTime? t1 = _tryParseTime(msg['timestamp']);
            DateTime? t2 = _tryParseTime(nextMsg['timestamp']);
            if (t1 != null && t2 != null && t2.difference(t1).abs().inMinutes > 5) {
              break;
            }
            group.add(nextMsg);
            j++;
          } else {
            break;
          }
        }

        if (group.length > 1) {
          String combinedCaption = '';
          for (var m in group) {
            final t = (m['text_content']?.toString() ?? '').trim();
            if (t.isNotEmpty) {
              combinedCaption = t;
              break;
            }
          }

          items.add({
            'is_grouped_images': true,
            'messages': group,
            'sender_type': sender,
            'timestamp': group.last['timestamp'] ?? msg['timestamp'],
            'text_content': combinedCaption,
            'status': group.any((m) => m['status'] == 'sending')
                ? 'sending'
                : (group.any((m) => m['status'] == 'failed')
                    ? 'failed'
                    : (group.last['status'] ?? 'sent')),
            'is_read': group.every((m) => m['is_read'] == true),
            'id': msg['id'],
          });
          i = j;
        } else {
          items.add(msg);
          i++;
        }
      } else {
        items.add(msg);
        i++;
      }
    }
    return items;
  }

  Widget _buildImageTile({
    required dynamic msg,
    required VoidCallback onTap,
    Widget? overlay,
  }) {
    final localFilePath = _extractLocalPath(msg);
    final imageUrl = _extractImageUrl(msg);

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          localFilePath != null
              ? ((kIsWeb || localFilePath.startsWith('blob:') || localFilePath.startsWith('http') || localFilePath.startsWith('data:'))
                  ? Image.network(localFilePath, fit: BoxFit.cover)
                  : Image.file(File(localFilePath), fit: BoxFit.cover))
              : (imageUrl != null
                  ? Image.network(
                      imageUrl,
                      fit: BoxFit.cover,
                      loadingBuilder: (ctx, child, progress) {
                        if (progress == null) return child;
                        return Container(
                          color: const Color(0xFFE2E8F0),
                          child: const Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0EA5E9)),
                            ),
                          ),
                        );
                      },
                      errorBuilder: (ctx, _, __) => Container(
                        color: const Color(0xFFF1F5F9),
                        child: const Center(
                          child: Icon(Icons.broken_image_rounded, color: Color(0xFF94A3B8), size: 24),
                        ),
                      ),
                    )
                  : Container(color: const Color(0xFFCBD5E1))),
          if (overlay != null) overlay,
        ],
      ),
    );
  }

  Widget _buildGroupedGridContent(List<dynamic> messages) {
    final count = messages.length;
    const double gap = 2.5;

    if (count == 2) {
      return SizedBox(
        height: 160,
        child: Row(
          children: [
            Expanded(
              child: _buildImageTile(
                msg: messages[0],
                onTap: () => _showFullScreenImage(context, allImages: messages, initialIndex: 0),
              ),
            ),
            const SizedBox(width: gap),
            Expanded(
              child: _buildImageTile(
                msg: messages[1],
                onTap: () => _showFullScreenImage(context, allImages: messages, initialIndex: 1),
              ),
            ),
          ],
        ),
      );
    }

    if (count == 3) {
      return SizedBox(
        height: 210,
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: _buildImageTile(
                msg: messages[0],
                onTap: () => _showFullScreenImage(context, allImages: messages, initialIndex: 0),
              ),
            ),
            const SizedBox(width: gap),
            Expanded(
              flex: 2,
              child: Column(
                children: [
                  Expanded(
                    child: _buildImageTile(
                      msg: messages[1],
                      onTap: () => _showFullScreenImage(context, allImages: messages, initialIndex: 1),
                    ),
                  ),
                  const SizedBox(height: gap),
                  Expanded(
                    child: _buildImageTile(
                      msg: messages[2],
                      onTap: () => _showFullScreenImage(context, allImages: messages, initialIndex: 2),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // 4 or more images: 2x2 Grid with +N badge for extras
    return SizedBox(
      height: 220,
      child: Column(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: _buildImageTile(
                    msg: messages[0],
                    onTap: () => _showFullScreenImage(context, allImages: messages, initialIndex: 0),
                  ),
                ),
                const SizedBox(width: gap),
                Expanded(
                  child: _buildImageTile(
                    msg: messages[1],
                    onTap: () => _showFullScreenImage(context, allImages: messages, initialIndex: 1),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: gap),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: _buildImageTile(
                    msg: messages[2],
                    onTap: () => _showFullScreenImage(context, allImages: messages, initialIndex: 2),
                  ),
                ),
                const SizedBox(width: gap),
                Expanded(
                  child: _buildImageTile(
                    msg: messages[3],
                    onTap: () => _showFullScreenImage(context, allImages: messages, initialIndex: 3),
                    overlay: count > 4
                        ? Container(
                            color: Colors.black.withValues(alpha: 0.55),
                            alignment: Alignment.center,
                            child: Text(
                              '+${count - 3}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.5,
                              ),
                            ),
                          )
                        : null,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupedImagesBubble(dynamic groupItem, bool isMe) {
    final List<dynamic> messages = (groupItem['messages'] as List?)?.cast<dynamic>() ?? [];
    if (messages.isEmpty) return const SizedBox.shrink();

    final textContent = groupItem['text_content']?.toString() ?? '';
    final hasCaption = textContent.trim().isNotEmpty;
    final firstMsg = messages.first;
    final lastMsg = messages.last;
    final msgId = firstMsg['id'] is int ? firstMsg['id'] : int.tryParse(firstMsg['id']?.toString() ?? '') ?? 0;
    final bool isHighlighted = _highlightedMessageId == msgId;

    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(16),
      topRight: const Radius.circular(16),
      bottomLeft: Radius.circular(isMe ? 16 : 4),
      bottomRight: Radius.circular(isMe ? 4 : 16),
    );

    return GestureDetector(
      key: _messageKeys[msgId],
      onLongPress: () {
        _showMessageContextMenu(firstMsg, isMe);
      },
      child: Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.74,
          ),
          decoration: BoxDecoration(
            color: hasCaption
                ? (isMe ? Colors.white : null)
                : Colors.transparent,
            gradient: (hasCaption && !isMe)
                ? const LinearGradient(
                    colors: [Color(0xFF0284C7), Color(0xFF0369A1)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            borderRadius: borderRadius,
            border: isHighlighted
                ? Border.all(color: const Color(0xFF0284C7), width: 2.2)
                : (hasCaption && isMe
                    ? Border.all(color: const Color(0xFFE2E8F0), width: 1.2)
                    : null),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isHighlighted ? 0.2 : 0.08),
                blurRadius: isHighlighted ? 12 : 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: borderRadius,
            child: Column(
              crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    _buildGroupedGridContent(messages),
                    if (!hasCaption)
                      Positioned(
                        bottom: 6,
                        right: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: _buildTimeRow(lastMsg, isMe, false, false, forceWhiteText: true),
                        ),
                      ),
                  ],
                ),
                if (hasCaption)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    child: Column(
                      crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                      children: [
                        Text(
                          textContent,
                          style: TextStyle(
                            fontSize: 14.5,
                            height: 1.35,
                            color: isMe ? const Color(0xFF1E293B) : Colors.white,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                        const SizedBox(height: 4),
                        _buildTimeRow(lastMsg, isMe, false, false),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showDeleteGroupedImagesDialog(List<dynamic> messages) {
    if (_isExecutive || widget.senderType == 'executive') {
      CustomSnackBar.show(
        context: context,
        message: 'Executives are not permitted to delete sent messages.',
        isError: true,
      );
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(topLeft: Radius.circular(24), topRight: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Delete Photos',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
              ),
              const SizedBox(height: 12),
              Text(
                'You want to delete these ${messages.length} photos?',
                style: const TextStyle(fontSize: 15, color: Color(0xFF475569), height: 1.4),
              ),
              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('Cancel', style: TextStyle(color: Color(0xFF475569), fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      for (var m in messages) {
                        if (m['id'] != null) {
                          await ApiService.deleteChatMessage(m['id'], senderType: widget.senderType);
                        }
                      }
                      _loadMessages();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFDC2626),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('Delete All', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildImageStandaloneBubble({
    required dynamic msg,
    required bool isMe,
    required String? imageUrl,
    required String? localFilePath,
    required String textContent,
    required int msgId,
    required bool isHighlighted,
  }) {
    final replyData = _parseReplyData(textContent);
    final cleanCaption = replyData != null ? replyData['cleanText'] as String : textContent;
    final hasCaption = cleanCaption.trim().isNotEmpty;
    final borderRadius = BorderRadius.only(
      topLeft: const Radius.circular(16),
      topRight: const Radius.circular(16),
      bottomLeft: Radius.circular(isMe ? 16 : 4),
      bottomRight: Radius.circular(isMe ? 4 : 16),
    );

    return GestureDetector(
      key: _messageKeys[msgId],
      onLongPress: () {
        _showMessageContextMenu(msg, isMe);
      },
      onTap: () {
        HapticFeedback.selectionClick();
        _showFullScreenImage(context, imageUrl: imageUrl, localFilePath: localFilePath);
      },
      child: Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.74,
          ),
          decoration: BoxDecoration(
            color: hasCaption
                ? (isMe ? Colors.white : null)
                : Colors.transparent,
            gradient: (hasCaption && !isMe)
                ? const LinearGradient(
                    colors: [Color(0xFF0284C7), Color(0xFF0369A1)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            borderRadius: borderRadius,
            border: isHighlighted
                ? Border.all(color: const Color(0xFF0284C7), width: 2.2)
                : (hasCaption && isMe
                    ? Border.all(color: const Color(0xFFE2E8F0), width: 1.2)
                    : null),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isHighlighted ? 0.2 : 0.08),
                blurRadius: isHighlighted ? 12 : 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: borderRadius,
            child: Column(
              crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (replyData != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                    child: _buildQuotedReplyBox(replyData: replyData, isMe: isMe),
                  ),
                Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.74,
                        minWidth: 160,
                        maxHeight: 320,
                        minHeight: 140,
                      ),
                      child: localFilePath != null
                          ? ((kIsWeb || localFilePath.startsWith('blob:') || localFilePath.startsWith('http') || localFilePath.startsWith('data:'))
                              ? Image.network(
                                  localFilePath,
                                  fit: BoxFit.cover,
                                  width: double.infinity,
                                )
                              : Image.file(
                                  File(localFilePath),
                                  fit: BoxFit.cover,
                                  width: double.infinity,
                                ))
                          : Image.network(
                              imageUrl!,
                              fit: BoxFit.cover,
                              width: double.infinity,
                              loadingBuilder: (ctx, child, progress) {
                                if (progress == null) return child;
                                return Container(
                                  height: 180,
                                  color: const Color(0xFFE2E8F0),
                                  alignment: Alignment.center,
                                  child: const SizedBox(
                                    width: 26,
                                    height: 26,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: Color(0xFF0EA5E9),
                                    ),
                                  ),
                                );
                              },
                              errorBuilder: (ctx, _, __) => Container(
                                height: 140,
                                color: const Color(0xFFF1F5F9),
                                alignment: Alignment.center,
                                child: const Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.broken_image_rounded, color: Color(0xFF94A3B8), size: 36),
                                    SizedBox(height: 6),
                                    Text('Could not load photo', style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12)),
                                  ],
                                ),
                              ),
                            ),
                    ),
                    if (!hasCaption)
                      Positioned(
                        bottom: 6,
                        right: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: _buildTimeRow(msg, isMe, false, false, forceWhiteText: true),
                        ),
                      ),
                  ],
                ),
                if (hasCaption)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                    child: Column(
                      crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                      children: [
                        Text(
                          cleanCaption,
                          style: TextStyle(
                            fontSize: 14.5,
                            height: 1.35,
                            color: isMe ? const Color(0xFF1E293B) : Colors.white,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                        const SizedBox(height: 4),
                        _buildTimeRow(msg, isMe, false, false),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }



  void _showDeleteMessageDialog(dynamic msg) {
    if (_isExecutive || widget.senderType == 'executive' || (msg is Map && msg['sender_type'] == 'executive')) {
      CustomSnackBar.show(
        context: context,
        message: 'Executives are not permitted to delete sent messages.',
        isError: true,
      );
      return;
    }
    final text = (msg is Map ? msg['text_content']?.toString() : '') ?? '';
    final replyData = _parseReplyData(text);
    final cleanText = replyData != null ? replyData['cleanText'] as String : text;
    if (_isOrderMessage(text) || _isOrderMessage(cleanText) ||
        _isBillMessage(text) || _isBillMessage(cleanText) ||
        _isOrderStatusEvent(text) || _isOrderStatusEvent(cleanText)) {
      CustomSnackBar.show(
        context: context,
        message: 'Orders and Bills cannot be deleted.',
        isError: true,
      );
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(topLeft: Radius.circular(24), topRight: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Delete Message',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
              ),
              const SizedBox(height: 12),
              const Text(
                'You want to delete this message?',
                style: TextStyle(fontSize: 15, color: Color(0xFF475569), height: 1.4),
              ),
              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('Cancel', style: TextStyle(color: Color(0xFF475569), fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      final success = await ApiService.deleteChatMessage(msg['id'], senderType: widget.senderType);
                      if (success) {
                        _loadMessages();
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFDC2626),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('Delete', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _scrollToOrder(int targetOrderId) => _scrollToMessage(targetOrderId);

  void _scrollToMessage(int targetMsgId) {
    final key = _messageKeys[targetMsgId];
    if (key != null && key.currentContext != null) {
      Scrollable.ensureVisible(
        key.currentContext!,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOutCubic,
        alignment: 0.5,
      );
    } else {
      final reversedMessages = _messages.reversed.toList();
      final index = reversedMessages.indexWhere((m) => m['id'] == targetMsgId || m['temp_id'] == targetMsgId);

      if (index != -1 && _scrollController.hasClients) {
        double estimatedOffset = 0.0;
        for (int i = 0; i < index; i++) {
          final m = reversedMessages[i];
          final text = m['text_content']?.toString() ?? '';
          if (_isOrderMessage(text) || _isBillMessage(text)) {
            estimatedOffset += 260.0;
          } else {
            estimatedOffset += 70.0;
          }
        }
        final targetOffset = estimatedOffset.clamp(0.0, _scrollController.position.maxScrollExtent);

        _scrollController.animateTo(
          targetOffset,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        ).then((_) {
          Future.delayed(const Duration(milliseconds: 80), () {
            final lateKey = _messageKeys[targetMsgId];
            if (lateKey?.currentContext != null) {
              Scrollable.ensureVisible(
                lateKey!.currentContext!,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeInOut,
                alignment: 0.5,
              );
            }
          });
        });
      }
    }

    _highlightTimer?.cancel();
    setState(() {
      _highlightedMessageId = targetMsgId;
    });
    _highlightTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() {
          _highlightedMessageId = null;
        });
      }
    });
  }

  bool _hasBillForOrder(dynamic orderMsg) {
    if (_messages.isEmpty) return false;
    final orderId = orderMsg['id'];
    if (orderId == null) return false;
    final orderIdStr = orderId.toString();

    return _messages.any((m) {
      final text = m['text_content']?.toString() ?? '';
      if (!_isBillMessage(text)) return false;
      // Match explicit order reference
      if (text.contains('Order #$orderIdStr') || text.contains('#$orderIdStr') || text.contains('#ORD-$orderIdStr')) {
        return true;
      }
      return false;
    });
  }

  bool _isBillMessage(String text) {
    if (text.isEmpty) return false;
    return text.startsWith('🧾 Order Bill') ||
        text.startsWith('🧾 ORDER BILL') ||
        text.contains('🧾 Order Bill') ||
        (text.contains('Order Bill') && (text.contains('Total Amount:') || text.contains('💰 Total') || text.contains('[ref:#')));
  }

  bool _isOrderStatusEvent(String text) {
    if (text.isEmpty) return false;
    final lower = text.toLowerCase();
    return lower.contains('order locked') ||
        lower.contains('order confirmed') ||
        lower.contains('order packing started') ||
        lower.contains('ready for pickup') ||
        lower.contains('order delivered') ||
        lower.contains('picked up successfully') ||
        lower.contains('order collection window expired');
  }

  dynamic _findBillForStatusEvent(dynamic statusMsg) {
    if (_messages.isEmpty) return null;
    if (statusMsg is Map) {
      final text = statusMsg['text_content']?.toString() ?? '';
      if (_isBillMessage(text)) {
        return statusMsg;
      }
    }

    final statusMsgId = statusMsg is Map ? statusMsg['id'] : null;
    int statusIndex = -1;
    if (statusMsgId != null) {
      statusIndex = _messages.indexWhere((m) => m is Map && m['id'] == statusMsgId);
    }
    if (statusIndex == -1) {
      statusIndex = _messages.indexOf(statusMsg);
    }

    // 1. Search backwards from the status event message to find the bill it belongs to
    if (statusIndex != -1) {
      for (int i = statusIndex; i >= 0; i--) {
        final m = _messages[i];
        if (m is Map) {
          final text = m['text_content']?.toString() ?? '';
          if (_isBillMessage(text)) {
            return m;
          }
        }
      }
    }

    // 2. Search entire list for the latest bill as fallback
    for (int i = _messages.length - 1; i >= 0; i--) {
      final m = _messages[i];
      if (m is Map) {
        final text = m['text_content']?.toString() ?? '';
        if (_isBillMessage(text)) {
          return m;
        }
      }
    }

    return null;
  }

  bool _isSupersededStatusEvent(int index) {
    if (index < 0 || index >= _messages.length) return false;
    final currentMsg = _messages[index];
    if (currentMsg is! Map) return false;
    final currentText = currentMsg['text_content']?.toString() ?? '';
    final replyData = _parseReplyData(currentText);
    final cleanCurrentText = replyData != null ? replyData['cleanText'] as String : currentText;
    if (!_isOrderStatusEvent(cleanCurrentText)) return false;

    final currentBill = _findBillForStatusEvent(currentMsg);
    if (currentBill != null) {
      final billText = currentBill['text_content']?.toString() ?? '';
      final isTokensWaived = currentBill['requires_token_lock'] == false || billText.contains('[token_lock:waived]');
      final isCustomerConfirmed = isTokensWaived ||
          currentBill['is_customer_confirmed'] == true ||
          currentBill['order_status'] == 'confirmed' ||
          currentBill['order_status'] == 'packed' ||
          currentBill['order_status'] == 'ready' ||
          currentBill['order_status'] == 'delivered' ||
          currentBill['order_status'] == 'forfeited' ||
          currentBill['order_status'] == 'cancelled_forfeited';
      if (isCustomerConfirmed) {
        return true;
      }
    }
    final currentBillId = currentBill != null ? currentBill['id'] : null;

    // Check if there is any newer order status event for this bill/order
    for (int j = index + 1; j < _messages.length; j++) {
      final laterMsg = _messages[j];
      if (laterMsg is! Map) continue;
      final laterText = laterMsg['text_content']?.toString() ?? '';
      final laterReplyData = _parseReplyData(laterText);
      final cleanLaterText = laterReplyData != null ? laterReplyData['cleanText'] as String : laterText;
      if (_isOrderStatusEvent(cleanLaterText)) {
        if (currentBillId != null) {
          final laterBill = _findBillForStatusEvent(laterMsg);
          if (laterBill != null && laterBill['id'] == currentBillId) {
            return true;
          }
        } else {
          return true;
        }
      }
    }
    return false;
  }

  bool _isOrderMessage(String text) {
    if (text.isEmpty) return false;
    return text.startsWith('🛍️ New Order') ||
        text.startsWith('🛒 New Order') ||
        text.startsWith('🛍 New Order') ||
        (text.contains('New Order') && !_isBillMessage(text));
  }

  Widget _buildOrderStatusEventCard(dynamic msg, String text) {
    final lower = text.toLowerCase();
    final bill = _findBillForStatusEvent(msg);
    final int? billMsgId = bill != null
        ? (bill['id'] is int ? bill['id'] : int.tryParse(bill['id']?.toString() ?? ''))
        : null;

    final bool isBillDelivered = bill != null && (bill['order_status'] == 'delivered' || bill['is_coins_refunded'] == true);
    final bool isBillForfeited = bill != null && (bill['is_deposit_forfeited'] == true || bill['order_status'] == 'forfeited');
    final bool isBillPackConfirmed = bill != null && bill['is_pack_confirmed'] == true;
    final int lockedCoins = (bill != null && bill['commitment_coins_locked'] != null)
        ? (bill['commitment_coins_locked'] is int
            ? bill['commitment_coins_locked'] as int
            : int.tryParse(bill['commitment_coins_locked'].toString()) ?? 0)
        : 0;

    DateTime? expiresAt;
    if (bill != null && bill['expires_at'] != null) {
      expiresAt = DateTime.tryParse(bill['expires_at'].toString())?.toLocal();
    }
    Duration? remaining;
    final String billText = bill != null ? (bill['text_content']?.toString() ?? '') : '';
    final bool isBillTokensWaived = bill != null && (
        bill['requires_token_lock'] == false ||
        billText.contains('[token_lock:waived]') ||
        billText.contains('Tokens: Waived') ||
        billText.contains('Tokens: none')
    );

    bool isTimeExpired = false;
    if (!isBillTokensWaived && expiresAt != null) {
      remaining = expiresAt.difference(DateTime.now());
      isTimeExpired = remaining.isNegative;
    }

    final bool isDelivered = isBillDelivered || lower.contains('order delivered') || lower.contains('picked up successfully');
    final bool isExpired = !isBillTokensWaived && (!isDelivered && (isBillForfeited || isTimeExpired || lower.contains('order collection window expired')));
    final bool isPacking = !isDelivered && !isExpired && (isBillPackConfirmed || lower.contains('order packing started') || lower.contains('order packed') || lower.contains('ready for pickup'));
    final bool isConfirmed = !isDelivered && !isExpired && !isPacking;

    final bool isCompany = widget.senderType == 'company' || widget.senderType == 'executive' || _isExecutive;

    // ── Theme Config per status ─────────────────────────────────────
    Color primaryColor;
    List<Color> gradientColors;
    IconData statusIcon;
    String tagText;
    String title;
    String subtitle;

    if (isDelivered) {
      primaryColor = CompanyGlassTokens.green;
      gradientColors = [const Color(0xFF1F9D55), const Color(0xFF177E43)];
      statusIcon = Icons.task_alt_rounded;
      tagText = 'PICKED UP';
      title = 'Order completed';
      subtitle = 'All items collected successfully at store counter.';

    } else if (isExpired) {
      primaryColor = CompanyGlassTokens.red;
      gradientColors = [const Color(0xFFD64545), const Color(0xFFB52E2E)];
      statusIcon = Icons.timer_off_rounded;
      tagText = 'EXPIRED';
      title = 'Pickup window expired';
      subtitle = 'Order collection window has expired.';

    } else if (isPacking) {
      primaryColor = const Color(0xFFB8540D);
      gradientColors = [const Color(0xFFC25710), const Color(0xFF9F4408)];
      statusIcon = Icons.inventory_2_rounded;
      tagText = 'PACKED & READY';
      title = 'Order is packed';
      if (!isBillTokensWaived && remaining != null && !remaining.isNegative) {
        subtitle = 'Packed and ready for pickup (${remaining.inHours}h ${remaining.inMinutes % 60}m remaining) — collect soon!';
      } else {
        subtitle = 'Packed and ready for counter pickup!';
      }

    } else {
      final bool isVerified = lower.contains('verified') ||
          (bill != null && bill['is_verified_customer'] == true);
      final bool isZeroTokenOrder = isVerified || isBillTokensWaived;

      primaryColor = CompanyGlassTokens.blue;
      gradientColors = [const Color(0xFF0A64D8), const Color(0xFF0852B3)];
      statusIcon = Icons.lock_rounded;

      if (isZeroTokenOrder) {
        tagText = isVerified ? 'VERIFIED BUYER' : 'ORDER CONFIRMED';
        title = 'Order locked & confirmed';
        subtitle = isVerified
            ? 'Trusted regular customer · Zero tokens required'
            : 'Direct order confirmed · Ready for packing';
      } else {
        tagText = 'ORDER LOCKED';
        title = 'Order locked & secured';
        int amt = lockedCoins;
        if (amt <= 0 && bill != null) {
          final bText = bill['text_content']?.toString() ?? '';
          final match = RegExp(r'(?:Total Amount:|Total:|₹|<\s*₹?)\s*(\d+)', caseSensitive: false).firstMatch(bText);
          if (match != null) {
            amt = int.tryParse(match.group(1) ?? '0') ?? 0;
          }
        }
        if (amt <= 0) amt = 200;
        subtitle = '$amt Frontlly Tokens locked · Ready for packing';
      }
    }

    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.88,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xF5FFFFFF), Color(0xDEFFFFFF)],
          ),
          border: Border.all(color: Colors.white, width: 1.2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x18141E3C),
              blurRadius: 22,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Header Banner ────────────────────────────────────
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: gradientColors,
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Icon(statusIcon, size: 15, color: Colors.white),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          tagText,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: 1.1,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: _buildTimeRow(msg, false, false, false, forceWhiteText: true),
                    ),
                  ],
                ),
              ),

              // ── Body ─────────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: primaryColor.withValues(alpha: 0.08),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: primaryColor.withValues(alpha: 0.2),
                          width: 1.5,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Icon(statusIcon, color: primaryColor, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF0F172A),
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            subtitle,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF475569),
                              fontWeight: FontWeight.w500,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // ── Progress Steps (Animated) ──────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                child: _buildAnimatedOrderStatusSteps(
                  isConfirmed: isConfirmed,
                  isPacking: isPacking,
                  isDelivered: isDelivered,
                  isExpired: isExpired,
                  isPackingLoading: _packingOrderId != null && (billMsgId == _packingOrderId || msg['id'] == _packingOrderId),
                  isDeliveringLoading: _deliveringOrderId != null && (billMsgId == _deliveringOrderId || msg['id'] == _deliveringOrderId),
                  primaryColor: primaryColor,
                ),
              ),

              // ── Action Section (Interactive on same card!) ─────────
              if (isConfirmed) ...[
                if (isCompany && billMsgId != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: (_packingOrderId == billMsgId) ? null : () => _companyPackOrder(billMsgId),
                        icon: (_packingOrderId == billMsgId)
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.inventory_2_rounded, size: 16),
                        label: Text(
                          (_packingOrderId == billMsgId)
                              ? 'Packing Order...'
                              : (isBillTokensWaived ? 'Mark Ready for Pickup' : 'Mark Packed & Ready for Pickup'),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 0.2),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: CompanyGlassTokens.blue,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                        ),
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F9FF),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFBAE6FD)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.hourglass_top_rounded, size: 14, color: Color(0xFF0284C7)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              isBillTokensWaived
                                  ? 'Direct Order: Store is preparing your items...'
                                  : 'Store is preparing & packing your items...',
                              style: const TextStyle(fontSize: 11, color: Color(0xFF0369A1), fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ] else if (isPacking) ...[
                if (isCompany && billMsgId != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!isBillTokensWaived)
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFFBEB),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFFFDE68A)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.schedule_rounded, size: 14, color: Color(0xFFD97706)),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    remaining != null && !remaining.isNegative
                                        ? 'Pickup Window: ${remaining.inHours}h ${remaining.inMinutes % 60}m remaining'
                                        : '6-Hour Pickup Window Active',
                                    style: const TextStyle(fontSize: 11, color: Color(0xFFB45309), fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: (_deliveringOrderId == billMsgId) ? null : () => _markOrderDelivered(billMsgId),
                            icon: (_deliveringOrderId == billMsgId)
                                ? const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.check_circle_rounded, size: 16),
                            label: Text(
                              (_deliveringOrderId == billMsgId)
                                  ? 'Confirming Pickup...'
                                  : 'Confirm Order Picked Up',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 0.2),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: CompanyGlassTokens.green,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFFDE68A)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.directions_walk_rounded, size: 15, color: Color(0xFFD97706)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              isBillTokensWaived
                                  ? 'Ready for pickup! Collect your items at the store counter.'
                                  : (remaining != null && !remaining.isNegative
                                      ? 'Ready for pickup! ${remaining.inHours}h ${remaining.inMinutes % 60}m left to collect.'
                                      : 'Ready for pickup! Please collect your order soon.'),
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFFB45309),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ] else if (isExpired) ...[
                if (isCompany && billMsgId != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () => _forfeitExpiredOrder(billMsgId),
                        icon: const Icon(Icons.gavel_rounded, size: 15),
                        label: const Text(
                          'Claim 10% Forfeited Deposit',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFDC2626), width: 1.2),
                          foregroundColor: const Color(0xFFDC2626),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFFECACA)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.error_outline_rounded, size: 15, color: Color(0xFFDC2626)),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '6-hour window expired. 10% penalty forfeited, 90% deposit refunded.',
                              style: TextStyle(fontSize: 11, color: Color(0xFF991B1B), fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ] else if (isDelivered) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFBBF7D0)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.verified_rounded, size: 15, color: Color(0xFF16A34A)),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Order fulfilled successfully. Deposit released.',
                            style: TextStyle(fontSize: 11, color: Color(0xFF15803D), fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAnimatedOrderStatusSteps({
    required bool isConfirmed,
    required bool isPacking,
    required bool isDelivered,
    required bool isExpired,
    required bool isPackingLoading,
    required bool isDeliveringLoading,
    required Color primaryColor,
  }) {
    final double fill1 = (isPacking || isDelivered || isExpired)
        ? 1.0
        : (isPackingLoading ? 0.65 : 0.0);
    final double fill2 = (isDelivered || isExpired)
        ? 1.0
        : (isDeliveringLoading ? 0.65 : 0.0);

    // Connector Line 1: Orange when packing/packed, Green when delivered
    final Color line1Color = isDelivered
        ? const Color(0xFF16A34A)
        : (isPacking ? const Color(0xFFD97706) : const Color(0xFF0284C7));

    // Connector Line 2: Green when delivered
    final Color line2Color = isExpired
        ? const Color(0xFFDC2626)
        : const Color(0xFF16A34A);

    return Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Step 1: Locked (Blue initially -> Orange when packed -> Green when delivered)
            _buildStepCircle(
              isActive: true,
              isCompleted: true,
              isLoading: false,
              activeColor: isDelivered
                  ? const Color(0xFF16A34A)
                  : (isPacking ? const Color(0xFFD97706) : const Color(0xFF0284C7)),
              icon: isDelivered ? Icons.check_circle_rounded : Icons.lock_rounded,
            ),

            // Connector Line 1 (Locked -> Packed)
            Expanded(
              child: _buildAnimatedConnector(
                fill: fill1,
                fillColor: line1Color,
                isLoading: isPackingLoading,
              ),
            ),

            // Step 2: Packed (Inactive -> Active Orange when packed -> Green when delivered)
            _buildStepCircle(
              isActive: isPacking || isDelivered || isExpired || isPackingLoading,
              isCompleted: isPacking || isDelivered || isExpired,
              isLoading: isPackingLoading,
              activeColor: isDelivered ? const Color(0xFF16A34A) : const Color(0xFFD97706),
              icon: Icons.inventory_2_rounded,
            ),

            // Connector Line 2 (Packed -> Picked Up)
            Expanded(
              child: _buildAnimatedConnector(
                fill: fill2,
                fillColor: line2Color,
                isLoading: isDeliveringLoading,
              ),
            ),

            // Step 3: Picked Up / Expired (Green when delivered)
            _buildStepCircle(
              isActive: isDelivered || isExpired || isDeliveringLoading,
              isCompleted: isDelivered || isExpired,
              isLoading: isDeliveringLoading,
              activeColor: isExpired ? const Color(0xFFDC2626) : const Color(0xFF16A34A),
              icon: isExpired ? Icons.timer_off_rounded : Icons.task_alt_rounded,
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Label 1: Locked
            SizedBox(
              width: 65,
              child: Text(
                'Locked',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: isDelivered
                      ? const Color(0xFF15803D)
                      : (isPacking ? const Color(0xFFD97706) : const Color(0xFF0284C7)),
                ),
              ),
            ),
            // Label 2: Packed
            Expanded(
              child: Center(
                child: Text(
                  isPackingLoading
                      ? 'Packing...'
                      : (isPacking ? 'Packed & Ready' : (isDelivered || isExpired ? 'Packed' : 'Pack')),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: isDelivered
                        ? const Color(0xFF15803D)
                        : (isPacking || isPackingLoading
                            ? const Color(0xFFD97706)
                            : const Color(0xFF94A3B8)),
                  ),
                ),
              ),
            ),
            // Label 3: Picked Up
            SizedBox(
              width: 65,
              child: Text(
                isDeliveringLoading
                    ? 'Completing...'
                    : (isExpired ? 'Expired' : 'Picked Up'),
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: isExpired
                      ? const Color(0xFFDC2626)
                      : (isDelivered ? const Color(0xFF15803D) : const Color(0xFF94A3B8)),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStepCircle({
    required bool isActive,
    required bool isCompleted,
    required bool isLoading,
    required Color activeColor,
    required IconData icon,
  }) {
    if (isLoading) {
      return Container(
        width: 26,
        height: 26,
        padding: const EdgeInsets.all(4.5),
        decoration: BoxDecoration(
          color: activeColor.withValues(alpha: 0.12),
          shape: BoxShape.circle,
          border: Border.all(color: activeColor, width: 1.5),
        ),
        child: CircularProgressIndicator(
          strokeWidth: 2,
          valueColor: AlwaysStoppedAnimation<Color>(activeColor),
        ),
      );
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: isCompleted ? activeColor : const Color(0xFFF8FAFC),
        shape: BoxShape.circle,
        border: Border.all(
          color: isCompleted ? activeColor : const Color(0xFFCBD5E1),
          width: 1.5,
        ),
        boxShadow: isCompleted
            ? [
                BoxShadow(
                  color: activeColor.withValues(alpha: 0.25),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                )
              ]
            : null,
      ),
      child: Center(
        child: Icon(
          icon,
          size: 14,
          color: isCompleted ? Colors.white : const Color(0xFF94A3B8),
        ),
      ),
    );
  }

  Widget _buildAnimatedConnector({
    required double fill,
    required Color fillColor,
    required bool isLoading,
  }) {
    return Container(
      height: 4,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFE2E8F0),
        borderRadius: BorderRadius.circular(2),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final totalWidth = constraints.maxWidth;
          return TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0.0, end: fill),
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeInOutCubic,
            builder: (context, val, child) {
              return Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  width: totalWidth * val.clamp(0.0, 1.0),
                  height: 4,
                  decoration: BoxDecoration(
                    color: fillColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildBillTile(dynamic msg, bool isMe) {
    final textContent = msg['text_content']?.toString() ?? '';

    // Parse referenced order ID if present in bill text
    int? referencedOrderId;
    final refMatch = RegExp(r'Order\s*#?(\d+)|#ORD-(\d+)|#(\d+)', caseSensitive: false).firstMatch(textContent);
    if (refMatch != null) {
      final idStr = refMatch.group(1) ?? refMatch.group(2) ?? refMatch.group(3);
      if (idStr != null) {
        referencedOrderId = int.tryParse(idStr);
      }
    }
    // Fallback: If legacy bill without explicit ID, find nearest previous order
    if (referencedOrderId == null) {
      final billId = msg['id'];
      for (var m in _messages) {
        final t = m['text_content']?.toString() ?? '';
        if (_isOrderMessage(t)) {
          if (billId == null || (m['id'] is int && billId is int && m['id'] <= billId)) {
            referencedOrderId = m['id'];
          }
        }
      }
    }

    // Parse total / estimated amount
    String amount = '';
    final amountMatch = RegExp(r'Total Amount:\s*([^\n\r]+)').firstMatch(textContent);
    if (amountMatch != null) {
      amount = amountMatch.group(1)?.trim() ?? '';
    } else {
      final ltMatch = RegExp(r'<\s*₹?\s*(\d+)').firstMatch(textContent);
      if (ltMatch != null) {
        amount = '< ₹${ltMatch.group(1)}';
      } else {
        final tildeMatch = RegExp(r'~\s*₹?\s*(\d+)').firstMatch(textContent);
        if (tildeMatch != null) {
          amount = '< ₹${tildeMatch.group(1)}';
        } else {
          final belowMatch = RegExp(r'Below\s*₹?\s*(\d+)', caseSensitive: false).firstMatch(textContent);
          if (belowMatch != null) {
            amount = '< ₹${belowMatch.group(1)}';
          } else {
            final altMatch = RegExp(r'₹([0-9,.]+)').firstMatch(textContent);
            if (altMatch != null) {
              amount = '₹${altMatch.group(1)}';
            }
          }
        }
      }
    }

    // Parse note
    String note = '';
    final noteMatch = RegExp(r'Note:\s*(.+)', caseSensitive: false).firstMatch(textContent);
    if (noteMatch != null) {
      note = noteMatch.group(1)?.replaceAll(RegExp(r'\[ref:#?\d+\]'), '').trim() ?? '';
    }

    // Parse items list with availability
    List<Map<String, dynamic>> itemsList = [];
    bool isParsingItems = false;
    for (var line in textContent.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.startsWith('Items:') || trimmed.startsWith('🛍️ Items:')) {
        isParsingItems = true;
        continue;
      }
      if (trimmed.startsWith('[ref:') || trimmed.startsWith('<!--')) {
        continue;
      }
      if (isParsingItems) {
        if (trimmed.startsWith('📝') || trimmed.startsWith('💰') || trimmed.startsWith('Total Amount:') || trimmed.isEmpty) {
          isParsingItems = false;
        } else {
          String rawItem = trimmed.replaceFirst(RegExp(r'^[•\-\*]\s*'), '');
          bool isAvailable = true;
          if (rawItem.startsWith('❌') || rawItem.toLowerCase().contains('(unavailable)') || rawItem.toLowerCase().contains('(out of stock)')) {
            isAvailable = false;
            rawItem = rawItem.replaceFirst(RegExp(r'^[❌✅]\s*'), '').replaceAll(RegExp(r'\(unavailable\)|\(out of stock\)', caseSensitive: false), '').trim();
          } else if (rawItem.startsWith('✅')) {
            rawItem = rawItem.replaceFirst(RegExp(r'^[✅]\s*'), '').trim();
          }
          itemsList.add({
            'name': rawItem,
            'available': isAvailable,
          });
        }
      }
    }

    return GestureDetector(
      onTap: () {
        if (referencedOrderId != null) {
          HapticFeedback.selectionClick();
          _scrollToOrder(referencedOrderId);
        }
      },
      child: Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.88,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xF5FFFFFF), Color(0xDEFFFFFF)],
            ),
            border: Border.all(color: Colors.white, width: 1.2),
            boxShadow: const [
              BoxShadow(
                color: Color(0x18141E3C),
                blurRadius: 22,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Header Accent (Liquid Glass Blue)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF0A64D8), Color(0xFF0852B3)],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.receipt_long_rounded, color: Colors.white, size: 18),
                          const SizedBox(width: 6),
                          const Text(
                            'Order Bill',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: -0.2,
                            ),
                          ),
                          if (msg['requires_token_lock'] == false ||
                              textContent.contains('[token_lock:waived]') ||
                              textContent.contains('Tokens: Waived') ||
                              textContent.contains('Tokens: none')) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.25),
                                borderRadius: BorderRadius.circular(100),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.bolt_rounded, size: 11, color: Colors.white),
                                  SizedBox(width: 2),
                                  Text(
                                    '0 Tokens',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: _buildTimeRow(msg, false, false, false, forceWhiteText: true),
                      ),
                    ],
                  ),
                ),

              // Main Price Display
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ESTIMATED ORDER PRICE',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF64748B),
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      amount.isNotEmpty ? amount : 'Price on Bill',
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFF0F172A),
                        letterSpacing: -0.8,
                      ),
                    ),

                    if (itemsList.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Divider(height: 1, color: Color(0xFFE2E8F0)),
                      const SizedBox(height: 10),
                      const Text(
                        'Items in this Order:',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF475569),
                        ),
                      ),
                      const SizedBox(height: 6),
                      ...itemsList.map(
                        (item) {
                          final bool isAvail = item['available'] == true;
                          final String name = item['name'] ?? '';
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                Icon(
                                  isAvail ? Icons.check_circle_rounded : Icons.cancel_rounded,
                                  size: 15,
                                  color: isAvail ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    name,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      decoration: isAvail ? null : TextDecoration.lineThrough,
                                      color: isAvail ? const Color(0xFF1E293B) : const Color(0xFF94A3B8),
                                    ),
                                  ),
                                ),
                                if (!isAvail) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFEF2F2),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: const Color(0xFFFECACA)),
                                    ),
                                    child: const Text(
                                      'Unavailable',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFFDC2626),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                    ],

                    if (note.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.edit_note_rounded, size: 16, color: Color(0xFF64748B)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                note,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: Color(0xFF334155),
                                  height: 1.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    _buildBillConfirmationSection(msg, amount),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  }

  Future<void> _fetchWallet() async {
    final prefs = await SharedPreferences.getInstance();
    if (widget.senderType == 'company') {
      final compId = _companyId > 0
          ? _companyId
          : (widget.companyId > 0 ? widget.companyId : (prefs.getInt('companyId') ?? prefs.getInt('companyid') ?? prefs.getInt('userId') ?? 0));
      if (compId > 0) {
        final wallet = await ApiService.fetchCompanyWallet(compId);
        if (wallet != null && mounted) {
          setState(() {
            _coinsBalance = (wallet['coins_balance'] as num?)?.toInt() ?? 0;
          });
        }
      }
      return;
    }

    int? targetId = _enduserId ?? widget.enduserId;
    if (targetId == null || targetId <= 0) {
      targetId = prefs.getInt('endUserId') ?? prefs.getInt('userId') ?? prefs.getInt('enduserid') ?? prefs.getInt('loggedInUserId');
    }
    final compId = _companyId > 0 ? _companyId : widget.companyId;
    if (targetId != null && targetId > 0) {
      final wallet = await ApiService.fetchEndUserWallet(
        targetId,
        companyId: compId > 0 ? compId : null,
      );
      if (wallet != null && mounted) {
        setState(() {
          _coinsBalance = (wallet['coins_balance'] as num?)?.toInt() ?? 0;
          _isVerifiedCustomer = wallet['is_verified_customer'] == true;
          _completedOrdersCount = (wallet['completed_orders_count'] as num?)?.toInt() ?? 0;
        });
      }
    }
  }

  Future<void> _confirmBillOrder(int msgId, int requiredCoins) async {
    if (_isConfirmingOrder) return;
    HapticFeedback.mediumImpact();
    setState(() => _isConfirmingOrder = true);
    try {
      final res = await ApiService.confirmOrderBill(msgId, requiredCoins: requiredCoins);
      if (res['success'] == true) {
        if (mounted) {
          final int lockedCoins = (res['coins_locked'] as num?)?.toInt() ?? requiredCoins;

          // 1. Credit company wallet (e.g. Navas Bakes)
          final int compId = _companyId > 0 ? _companyId : widget.companyId;
          if (compId > 0 && lockedCoins > 0) {
            await WalletService.creditTokens(
              role: UserRole.company,
              id: compId,
              amount: lockedCoins,
              reason: 'Customer locked tokens for Order #$msgId',
              tokenType: TokenType.standard,
            );
          }

          // 2. Deduct from customer wallet
          final int? targetEnduserId = _enduserId ?? widget.enduserId;
          if (targetEnduserId != null && targetEnduserId > 0 && lockedCoins > 0) {
            await WalletService.deductTokens(
              role: UserRole.enduser,
              id: targetEnduserId,
              amount: lockedCoins,
              reason: 'Locked tokens for Order #$msgId',
              tokenType: TokenType.standard,
            );
          }

          setState(() {
            if (res['coins_balance'] != null) {
              _coinsBalance = (res['coins_balance'] as num).toInt();
            } else if (!_isVerifiedCustomer && lockedCoins > 0) {
              _coinsBalance = (_coinsBalance - lockedCoins).clamp(0, 99999999);
            }
            for (var m in _messages) {
              if (m['id']?.toString() == msgId.toString()) {
                m['is_customer_confirmed'] = true;
                m['commitment_coins_locked'] = lockedCoins;
                m['order_status'] = 'confirmed';
              }
              if (_isOrderMessage(m['text_content']?.toString() ?? '')) {
                if (m['order_status'] == 'accepted') {
                  m['order_status'] = 'confirmed';
                }
              }
            }
          });
          CustomSnackBar.show(
            context: context,
            message: lockedCoins > 0
                ? 'Order Locked! $lockedCoins Tokens transferred to store.'
                : 'Order confirmed successfully',
            isError: false,
          );
          _loadMessages();
          _fetchWallet();
        }
      } else {
        if (mounted) {
          CustomSnackBar.show(
            context: context,
            message: res['error'] ?? 'Failed to confirm order',
            isError: true,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(context: context, message: 'Error: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _isConfirmingOrder = false);
    }
  }

  Future<void> _markOrderDelivered(int msgId) async {
    if (_deliveringOrderId == msgId) return;
    HapticFeedback.mediumImpact();
    setState(() => _deliveringOrderId = msgId);
    try {
      dynamic targetMsg;
      for (var m in _messages) {
        if (m is Map && m['id'] == msgId) {
          targetMsg = m;
          break;
        }
      }
      final int lockedCoins = (targetMsg != null && targetMsg['commitment_coins_locked'] != null)
          ? (targetMsg['commitment_coins_locked'] is int
              ? targetMsg['commitment_coins_locked'] as int
              : int.tryParse(targetMsg['commitment_coins_locked'].toString()) ?? 0)
          : 0;

      final res = await ApiService.completeOrderDelivery(msgId);
      if (res['success'] == true) {
        // Refund locked tokens: Deduct from company, refund 100% back to customer
        if (lockedCoins > 0) {
          final int compId = _companyId > 0 ? _companyId : widget.companyId;
          final int? targetEnduserId = _enduserId ?? widget.enduserId;
          if (compId > 0) {
            await WalletService.deductTokens(
              role: UserRole.company,
              id: compId,
              amount: lockedCoins,
              reason: 'Order #$msgId Pickup Token Refund to Customer',
              tokenType: TokenType.standard,
            );
          }
          if (targetEnduserId != null && targetEnduserId > 0) {
            await WalletService.refundCoins(
              role: UserRole.enduser,
              id: targetEnduserId,
              amount: lockedCoins,
              reason: 'Order #$msgId Pickup Token Refund',
              referenceId: msgId.toString(),
            );
          }
        }

        if (mounted) {
          setState(() {
            for (var m in _messages) {
              if (m['id'] == msgId) {
                m['order_status'] = 'delivered';
                m['is_coins_refunded'] = true;
              }
            }
          });
          CustomSnackBar.show(
            context: context,
            message: lockedCoins > 0
                ? 'Order picked up! $lockedCoins Tokens refunded to customer.'
                : 'Order marked as picked up & completed successfully',
            isError: false,
          );
          _loadMessages();
          _fetchWallet();
        }
      } else {
        if (mounted) {
          CustomSnackBar.show(
            context: context,
            message: res['error'] ?? 'Failed to complete order',
            isError: true,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(context: context, message: 'Error: $e', isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _deliveringOrderId = null);
      }
    }
  }

  void _showWalletSheet() {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  const frontllyCoinIcon(size: 32),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Frontlly Token Wallet',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          _isVerifiedCustomer
                              ? '⭐ Verified Regular Customer (This Store)'
                              : '$_completedOrdersCount / 5 orders with this store to become Verified',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: _isVerifiedCustomer ? const Color(0xFF16A34A) : const Color(0xFF0284C7),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 110),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        '$_coinsBalance',
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'In-Store Order Locking Policy:',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF334155)),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _isVerifiedCustomer
                          ? '• You have completed 5+ orders with this store and are a Verified Regular Customer!\n• 0 tokens required for orders placed with this store.'
                          : '• Frontlly Tokens lock orders for physical in-store counter pickup.\n• Cost: 1 Token per ₹1 of Bill.\n• 100% of locked tokens are REFUNDED back to you upon counter pickup within 6 hours!\n• If order is not collected within 6 hours, tokens are forfeited to the store.\n• Complete 5 orders with this store to become a Verified Regular Customer!',
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B), height: 1.4),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F172A),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Close', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showCompanyWalletSheet() {
    HapticFeedback.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  const frontllyCoinIcon(size: 32),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Text(
                          'Store Token Balance',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          'In-Store Order Commitment Balance',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF16A34A),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 110),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        '$_coinsBalance',
                        style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text(
                      'Store Protection Policy:',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF1E293B)),
                    ),
                    SizedBox(height: 6),
                    Text(
                      '• Frontlly Tokens protect your store against uncollected orders.\n• When a customer locks an order, 1 Token per ₹1 of Bill is credited to your store wallet.\n• Pack items and have them ready at the counter for pickup.\n• Verified regular customers have completed 5+ successful orders with you.',
                      style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B), height: 1.45),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F172A),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: const Text('Close', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showPreConfirmDialog(int msgId, int requiredCoins) {
    if (requiredCoins <= 0) {
      _confirmBillOrder(msgId, 0);
      return;
    }
    HapticFeedback.mediumImpact();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(28),
          topRight: Radius.circular(28),
        ),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Drag Handle
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBD5E1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 18),

              // Title Header
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Lock Order for Pickup',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0F172A),
                      letterSpacing: -0.4,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Guaranteed with In-Store Order Lock',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Commitment Deposit Banner
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0369A1), Color(0xFF0284C7)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        const Expanded(
                          child: Text(
                            'ORDER LOCK TOKENS REQUIRED',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(100),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.account_balance_wallet_rounded, size: 13, color: Colors.white),
                              const SizedBox(width: 5),
                              Text(
                                'Wallet: $_coinsBalance',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        children: [
                          Text(
                            '$requiredCoins',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Text(
                            'Frontlly Tokens',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Feature details container
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  children: [
                    _buildModalRuleRow(
                      icon: Icons.storefront_rounded,
                      iconColor: const Color(0xFF0284C7),
                      title: 'In-Store Counter Pickup',
                      subtitle: 'The store will assemble and pack your order for physical counter collection.',
                    ),
                    const Divider(height: 18, color: Color(0xFFE2E8F0)),
                    _buildModalRuleRow(
                      icon: Icons.lock_outline_rounded,
                      iconColor: const Color(0xFF0284C7),
                      title: 'Order Lock Commitment',
                      subtitle: '$requiredCoins Tokens will be locked to guarantee your order. 100% of tokens will be refunded to you when picked up at the store counter!',
                    ),
                    const Divider(height: 18, color: Color(0xFFE2E8F0)),
                    _buildModalRuleRow(
                      icon: Icons.access_time_filled_rounded,
                      iconColor: const Color(0xFF0284C7),
                      title: '6-Hour Collection Window',
                      subtitle: 'Collect your order within 6 hours. If not collected, tokens will be forfeited to the store.',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Action Buttons
              Row(
                children: [
                  Expanded(
                    flex: 1,
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        side: const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _confirmBillOrder(msgId, requiredCoins);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0284C7),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text(
                        'Agree',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModalRuleRow({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: iconColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: iconColor, size: 18),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: Color(0xFF64748B),
                  height: 1.3,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _companyPackOrder(int msgId) async {
    if (_packingOrderId == msgId) return;
    HapticFeedback.mediumImpact();
    setState(() => _packingOrderId = msgId);
    try {
      final res = await ApiService.companyPackOrder(msgId);
      if (res['success'] == true) {
        if (mounted) {
          setState(() {
            for (var m in _messages) {
              if (m['id'] == msgId) {
                m['is_pack_confirmed'] = true;
                m['pack_confirmed_at'] = res['pack_confirmed_at'];
                m['expires_at'] = res['expires_at'];
                m['order_status'] = 'packed';
              }
            }
          });
          dynamic targetMsg;
          for (var m in _messages) {
            if (m['id'] == msgId) {
              targetMsg = m;
              break;
            }
          }
          final String targetText = targetMsg != null ? (targetMsg['text_content']?.toString() ?? '') : '';
          final bool isWaived = targetMsg != null && (
              targetMsg['requires_token_lock'] == false ||
              targetText.contains('[token_lock:waived]') ||
              targetText.contains('Tokens: Waived') ||
              targetText.contains('Tokens: none')
          );
          CustomSnackBar.show(
            context: context,
            message: isWaived
                ? 'Order marked ready for pickup! Customer has been notified.'
                : 'Order accepted & packed! 6-Hour customer collection timer is now running.',
            isError: false,
          );
          _loadMessages();
        }
      } else {
        if (mounted) {
          CustomSnackBar.show(
            context: context,
            message: res['error'] ?? 'Failed to pack order',
            isError: true,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(context: context, message: 'Error: $e', isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _packingOrderId = null);
      }
    }
  }

  Future<void> _forfeitExpiredOrder(int msgId) async {
    HapticFeedback.heavyImpact();
    dynamic targetMsg;
    for (var m in _messages) {
      if (m is Map && m['id'] == msgId) {
        targetMsg = m;
        break;
      }
    }
    final String targetText = targetMsg != null ? (targetMsg['text_content']?.toString() ?? '') : '';
    final int lockedCoins = (targetMsg != null && targetMsg['commitment_coins_locked'] != null)
        ? (targetMsg['commitment_coins_locked'] is int ? targetMsg['commitment_coins_locked'] as int : int.tryParse(targetMsg['commitment_coins_locked'].toString()) ?? 0)
        : 0;
    final bool isWaived = targetMsg != null && (
        targetMsg['requires_token_lock'] == false ||
        lockedCoins == 0 ||
        targetText.contains('[token_lock:waived]') ||
        targetText.contains('Tokens: Waived') ||
        targetText.contains('Tokens: none')
    );

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          isWaived ? 'Close Expired Order?' : 'Claim Expired Order Tokens?',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
        content: Text(
          isWaived
              ? 'Customer did not pick up the items within the 6-hour window. Mark this direct order as expired and closed?'
              : 'Customer did not pick up the items within the 6-hour window. The $lockedCoins tokens will remain permanently in your store wallet with no refund issued to customer.',
          style: const TextStyle(fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B))),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
            child: Text(isWaived ? 'Yes, Close Order' : 'Yes, Claim Tokens'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final res = await ApiService.forfeitOrderCoins(msgId);
      if (res['success'] == true) {
        if (mounted) {
          setState(() {
            for (var m in _messages) {
              if (m['id'] == msgId) {
                m['order_status'] = 'forfeited';
                m['is_coins_refunded'] = false;
              }
            }
          });
          CustomSnackBar.show(
            context: context,
            message: (isWaived || lockedCoins <= 0)
                ? 'Order marked as expired and closed.'
                : '$lockedCoins Tokens permanently retained in store wallet. Order closed.',
            isError: false,
          );
          _loadMessages();
          _fetchWallet();
        }
      } else {
        if (mounted) {
          CustomSnackBar.show(context: context, message: res['error'] ?? 'Forfeit failed', isError: true);
        }
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.show(context: context, message: 'Error: $e', isError: true);
      }
    }
  }

  void _showChatRechargeModal() async {
    final prefs = await SharedPreferences.getInstance();
    final bool isCompany = widget.senderType == 'company';
    int? targetId;
    if (isCompany) {
      targetId = _companyId > 0
          ? _companyId
          : (widget.companyId > 0 ? widget.companyId : (prefs.getInt('companyId') ?? prefs.getInt('companyid') ?? prefs.getInt('userId') ?? 0));
    } else {
      targetId = _enduserId ?? widget.enduserId;
      if (targetId == null || targetId <= 0) {
        targetId = prefs.getInt('endUserId') ?? prefs.getInt('userId') ?? prefs.getInt('enduserid') ?? prefs.getInt('loggedInUserId');
      }
    }
    if (targetId == null || targetId <= 0) return;

    if (!mounted) return;
    FrontllyRechargeModal.show(
      context,
      role: isCompany ? UserRole.company : UserRole.enduser,
      id: targetId,
      currentBalance: _coinsBalance,
      onSuccess: (newBalance, rechargeAmount) {
        if (mounted) {
          setState(() {
            _coinsBalance = newBalance;
          });
          _fetchWallet();
        }
      },
    );
  }

  Widget _buildBillConfirmationSection(dynamic msg, String amountStr) {
    final int msgId = msg['id'] ?? 0;
    final String textContent = msg['text_content']?.toString() ?? '';
    final bool isTokensWaived = msg['requires_token_lock'] == false ||
        textContent.contains('[token_lock:waived]') ||
        textContent.contains('Tokens: Waived') ||
        textContent.contains('Tokens: none');

    final bool isCustomerConfirmed = isTokensWaived ||
        msg['is_customer_confirmed'] == true ||
        msg['is_customer_confirmed'] == 1 ||
        msg['is_customer_confirmed']?.toString() == 'true' ||
        msg['order_status'] == 'confirmed' ||
        msg['order_status'] == 'packed' ||
        msg['order_status'] == 'ready' ||
        msg['order_status'] == 'delivered' ||
        msg['order_status'] == 'forfeited' ||
        msg['order_status'] == 'cancelled_forfeited';
    final bool isPackConfirmed = msg['is_pack_confirmed'] == true;
    final bool isDelivered = msg['order_status'] == 'delivered';
    final bool isForfeited = !isTokensWaived && (msg['order_status'] == 'forfeited' ||
        msg['order_status'] == 'cancelled_forfeited' ||
        msg['is_coins_refunded'] == true);
    final int lockedCoins = msg['commitment_coins_locked'] ?? 0;

    // Parse expiration and calculate remaining time (ONLY for token-locked orders!)
    DateTime? expiresAt;
    if (!isTokensWaived && msg['expires_at'] != null) {
      expiresAt = DateTime.tryParse(msg['expires_at'].toString())?.toLocal();
    }
    Duration? remaining;
    bool isExpired = false;
    if (expiresAt != null) {
      remaining = expiresAt.difference(DateTime.now());
      isExpired = remaining.isNegative;
    }

    // Parse amount for 100% deposit calculation (1 Coin = ₹1)
    double parsedAmt = 0.0;
    final cleaned = amountStr.replaceAll(RegExp(r'[^0-9.]'), '');
    parsedAmt = double.tryParse(cleaned) ?? 0.0;
    final int requiredCoins = parsedAmt > 0 ? parsedAmt.round() : 10;

    final bool isEndUser = widget.senderType == 'enduser';
    final bool isCompany = widget.senderType == 'company';

    Color sectionBg = const Color(0xFFEFF6FF);
    Color borderColor = const Color(0xFFBFDBFE);

    if (isDelivered) {
      sectionBg = const Color(0xFFF0FDF4);
      borderColor = const Color(0xFFBBF7D0);
    } else if (isForfeited) {
      sectionBg = const Color(0xFFFEF2F2);
      borderColor = const Color(0xFFFECACA);
    } else if (isPackConfirmed) {
      if (isExpired) {
        sectionBg = const Color(0xFFFEF2F2);
        borderColor = const Color(0xFFFCA5A5);
      } else if (remaining != null && remaining.inHours < 3) {
        sectionBg = const Color(0xFFFFFBEB);
        borderColor = const Color(0xFFFDE68A);
      } else {
        sectionBg = const Color(0xFFF0FDF4);
        borderColor = const Color(0xFFBBF7D0);
      }
    } else if (isCustomerConfirmed) {
      sectionBg = const Color(0xFFF0F9FF);
      borderColor = const Color(0xFFBAE6FD);
    } else if (isCompany) {
      sectionBg = isTokensWaived ? const Color(0xFFF0F9FF) : const Color(0xFFFEF3C7);
      borderColor = isTokensWaived ? const Color(0xFFBAE6FD) : const Color(0xFFFCD34D);
    } else if (isTokensWaived) {
      sectionBg = const Color(0xFFF0F9FF);
      borderColor = const Color(0xFFBAE6FD);
    }

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: sectionBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isCustomerConfirmed) ...[
            Row(
              children: [
                Icon(
                  isDelivered
                      ? Icons.task_alt_rounded
                      : (isForfeited ? Icons.cancel_rounded : (isPackConfirmed ? Icons.inventory_2_rounded : Icons.lock_rounded)),
                  color: isDelivered
                      ? const Color(0xFF16A34A)
                      : (isForfeited ? const Color(0xFFDC2626) : (isPackConfirmed ? const Color(0xFFD97706) : const Color(0xFF0284C7))),
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isDelivered
                        ? (lockedCoins > 0 ? 'Order Picked Up & Completed (Tokens Refunded)' : 'Order Picked Up & Completed')
                        : (isForfeited
                            ? (lockedCoins > 0 ? 'Order Expired (Tokens Kept by Store)' : 'Order Expired (Pickup Window Expired)')
                            : (isPackConfirmed
                                ? 'Order Ready for Pickup'
                                : (isTokensWaived ? 'Order Confirmed (Direct Order)' : 'Order Locked by Customer ($lockedCoins Tokens)'))),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: isDelivered
                          ? const Color(0xFF15803D)
                          : (isForfeited ? const Color(0xFFDC2626) : (isPackConfirmed ? const Color(0xFFB45309) : const Color(0xFF0369A1))),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              isDelivered
                  ? (lockedCoins > 0
                      ? 'All items collected at counter. $lockedCoins Tokens refunded to customer.'
                      : 'All items handed over successfully at counter.')
                  : (isForfeited
                      ? (lockedCoins > 0
                          ? 'Customer did not pick up order within 6 hours. $lockedCoins Tokens retained by store.'
                          : 'Customer did not pick up order within 6 hours.')
                      : (isPackConfirmed
                          ? (isCompany
                              ? 'Customer notified. Order is ready for counter pickup.'
                              : 'Your items are packed and ready for pickup at store counter!')
                          : (isTokensWaived
                              ? (isCompany ? 'Order accepted without tokens. Prepare items and mark ready.' : 'Store has confirmed your order and is preparing items.')
                              : (lockedCoins > 0 ? '$lockedCoins Frontlly Tokens secured. 100% refunded upon counter pickup.' : 'Order confirmed.')))),
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF475569), fontWeight: FontWeight.w500),
            ),
          ] else ...[
            // Customer has not yet confirmed the bill
            if (isCompany) ...[
              if (isTokensWaived) ...[
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF16A34A).withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.bolt_rounded, color: Color(0xFF16A34A), size: 18),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'DIRECT ORDER (NO TOKENS)',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF15803D),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'Awaiting customer confirmation. Token requirement has been waived for this order.',
                  style: TextStyle(fontSize: 11.5, color: Color(0xFF166534), fontWeight: FontWeight.w500),
                ),
              ] else ...[
                const Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, color: Color(0xFFD97706), size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'DO NOT PACK YET',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFFB45309),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'Waiting for customer to lock order with tokens. Do not pack yet to prevent uncollected orders.',
                  style: TextStyle(fontSize: 11.5, color: Color(0xFF78350F), fontWeight: FontWeight.w500),
                ),
              ],
            ] else if (isEndUser) ...[
              if (isTokensWaived) ...[
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF16A34A).withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.bolt_rounded, color: Color(0xFF16A34A), size: 18),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Direct Order Confirmation',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF15803D),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  'The store has waived token requirements for this order. You can confirm directly at zero cost!',
                  style: TextStyle(fontSize: 11.5, color: Color(0xFF166534), fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isConfirmingOrder
                        ? null
                        : () => _confirmBillOrder(msgId, 0),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF16A34A),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: _isConfirmingOrder
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.check_circle_rounded, size: 16),
                              SizedBox(width: 6),
                              Text(
                                'Accept & Confirm Order',
                                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                  ),
                ),
              ] else ...[
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _isVerifiedCustomer
                            ? 'Verified Regular Customer (0 Tokens Needed)'
                            : 'In-Store Pickup Guarantee Required',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: _isVerifiedCustomer ? const Color(0xFF15803D) : const Color(0xFF0369A1),
                        ),
                      ),
                    ),
                  ],
                ),
                if (!_isVerifiedCustomer) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Tokens Required:',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                            ),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Text(
                                  '$requiredCoins Tokens',
                                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Color(0xFF0284C7)),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 8),
                          child: Divider(height: 1, color: Color(0xFFF1F5F9)),
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Your Token Balance:',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                            ),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Text(
                                  '$_coinsBalance Tokens',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: _coinsBalance >= requiredCoins ? const Color(0xFF16A34A) : const Color(0xFFDC2626),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (_coinsBalance < requiredCoins) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: _showChatRechargeModal,
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFF0284C7)),
                          foregroundColor: const Color(0xFF0284C7),
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text(
                          'Recharge Tokens Now',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    '$requiredCoins Tokens required to lock order.',
                    style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
                  ),
                ],
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isConfirmingOrder
                        ? null
                        : () {
                            if (!_isVerifiedCustomer && _coinsBalance < requiredCoins) {
                              _showChatRechargeModal();
                              return;
                            }
                            if (_isVerifiedCustomer) {
                              _confirmBillOrder(msgId, 0);
                            } else {
                              _showPreConfirmDialog(msgId, requiredCoins);
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: (!_isVerifiedCustomer && _coinsBalance < requiredCoins)
                          ? const Color(0xFFD97706)
                          : const Color(0xFF0284C7),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: _isConfirmingOrder
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : Text(
                            _isVerifiedCustomer
                                ? 'Accept & Confirm Order'
                                : (_coinsBalance < requiredCoins
                                    ? 'Recharge Tokens to Lock ($requiredCoins needed)'
                                    : 'Lock Order ($requiredCoins Tokens)'),
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                          ),
                  ),
                ),
              ],
            ],
          ],
        ],
      ),
    );
  }

  void _showSendBillModal(dynamic orderMsg) {
    final textContent = orderMsg['text_content']?.toString() ?? '';
    final List<String> extractedItems = textContent
        .split('\n')
        .where((l) =>
            l.trim().isNotEmpty &&
            !l.toLowerCase().contains('new order') &&
            !l.toLowerCase().contains('order summary') &&
            !l.toLowerCase().contains('total amount') &&
            !l.toLowerCase().contains('order bill') &&
            !l.toLowerCase().startsWith('from:') &&
            !l.toLowerCase().startsWith('buyer:') &&
            !l.toLowerCase().startsWith('note:'))
        .map((l) {
          var itemStr = l.trim().replaceFirst(RegExp(r'^[^a-zA-Z0-9]+'), '').trim();
          itemStr = itemStr.replaceAll(RegExp(r'\s*-\s*₹?[0-9,.]+\s*$'), '').trim();
          return itemStr;
        })
        .where((l) => l.isNotEmpty)
        .toList();

    final Map<int, bool> itemAvailability = {
      for (int i = 0; i < extractedItems.length; i++) i: true,
    };

    String selectedOption = '< 200';
    final List<String> priceOptions = [
      '< 100',
      '< 200',
      '< 500',
      '< 1000',
      'Custom',
    ];
    final TextEditingController customAmountController = TextEditingController();

    final TextEditingController noteController = TextEditingController();
    bool requireTokens = true;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFFF4F7FD),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final bottomPadding = MediaQuery.of(ctx).padding.bottom;
            final availableCount = itemAvailability.values.where((v) => v).length;
            final customText = customAmountController.text.trim();
            final String effectiveAmount = selectedOption == 'Custom'
                ? '< ${customText.isNotEmpty ? customText : "..."}'
                : selectedOption;

            return SafeArea(
              top: false,
              child: Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 14,
                  bottom: MediaQuery.of(ctx).viewInsets.bottom + (bottomPadding > 0 ? bottomPadding + 16 : 24),
                ),
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFD0D7E6),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      // Sheet Header
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Send order bill',
                            style: CompanyGlassTokens.textStyle(
                              size: 21,
                              weight: FontWeight.w800,
                              letterSpacing: -0.4,
                            ),
                          ),
                          GestureDetector(
                            onTap: () => Navigator.pop(ctx),
                            child: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x14141E3C),
                                    blurRadius: 8,
                                    offset: Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: CompanyGlassTokens.ink,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // Order Products Checklist Section
                      if (extractedItems.isNotEmpty) ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'ORDER PRODUCTS',
                              style: CompanyGlassTokens.textStyle(
                                size: 11.5,
                                weight: FontWeight.w800,
                                color: CompanyGlassTokens.blue,
                                letterSpacing: 0.7,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: availableCount == extractedItems.length
                                    ? CompanyGlassTokens.greenSoft
                                    : const Color(0xFFFFF3DF),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                '$availableCount/${extractedItems.length} available',
                                style: CompanyGlassTokens.textStyle(
                                  size: 11.5,
                                  weight: FontWeight.w700,
                                  color: availableCount == extractedItems.length
                                      ? CompanyGlassTokens.green
                                      : const Color(0xFFB45309),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        GlassCard(
                          borderRadius: 22,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 180),
                            child: ListView.separated(
                              shrinkWrap: true,
                              physics: const BouncingScrollPhysics(),
                              itemCount: extractedItems.length,
                              separatorBuilder: (_, _) => const Divider(
                                height: 1,
                                color: CompanyGlassTokens.divider,
                              ),
                              itemBuilder: (context, index) {
                                final item = extractedItems[index];
                                final isAvail = itemAvailability[index] ?? true;
                                return InkWell(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setModalState(() {
                                      itemAvailability[index] = !isAvail;
                                    });
                                  },
                                  borderRadius: BorderRadius.circular(10),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                      horizontal: 4,
                                    ),
                                    child: Row(
                                      children: [
                                        AnimatedContainer(
                                          duration: const Duration(milliseconds: 150),
                                          width: 22,
                                          height: 22,
                                          decoration: BoxDecoration(
                                            color: isAvail
                                                ? CompanyGlassTokens.blue
                                                : Colors.white,
                                            borderRadius: BorderRadius.circular(6),
                                            border: Border.all(
                                              color: isAvail
                                                  ? CompanyGlassTokens.blue
                                                  : const Color(0xFFCBD5E1),
                                              width: 1.5,
                                            ),
                                          ),
                                          child: isAvail
                                              ? const Icon(
                                                  Icons.check_rounded,
                                                  size: 16,
                                                  color: Colors.white,
                                                )
                                              : null,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            item,
                                            style: CompanyGlassTokens.textStyle(
                                              size: 14,
                                              weight: FontWeight.w600,
                                              color: isAvail
                                                  ? CompanyGlassTokens.ink
                                                  : CompanyGlassTokens.subtle,
                                            ).copyWith(
                                              decoration: isAvail
                                                  ? null
                                                  : TextDecoration.lineThrough,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 9,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isAvail
                                                ? CompanyGlassTokens.greenSoft
                                                : CompanyGlassTokens.redSoft,
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Text(
                                            isAvail ? 'In stock' : 'Out of stock',
                                            style: CompanyGlassTokens.textStyle(
                                              size: 11,
                                              weight: FontWeight.w700,
                                              color: isAvail
                                                  ? CompanyGlassTokens.green
                                                  : CompanyGlassTokens.red,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],

                      // Price Estimate Header
                      Text(
                        'SELECT PRICE ESTIMATE',
                        style: CompanyGlassTokens.textStyle(
                          size: 11.5,
                          weight: FontWeight.w800,
                          color: CompanyGlassTokens.blue,
                          letterSpacing: 0.7,
                        ),
                      ),
                      const SizedBox(height: 10),

                      // 2-Column Price Estimate Pills
                      GridView.count(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisCount: 2,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 3.1,
                        children: priceOptions.map((opt) {
                          final isSelected = selectedOption == opt;
                          final label = opt == 'Custom'
                              ? 'Custom amount'
                              : opt.replaceAll(' ', '');
                          return GestureDetector(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setModalState(() => selectedOption = opt);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? CompanyGlassTokens.blue
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(22),
                                border: Border.all(
                                  color: isSelected
                                      ? CompanyGlassTokens.blue
                                      : Colors.white,
                                ),
                                boxShadow: isSelected
                                    ? null
                                    : const [
                                        BoxShadow(
                                          color: Color(0x12141E3C),
                                          blurRadius: 10,
                                          offset: Offset(0, 4),
                                        ),
                                      ],
                              ),
                              child: Text(
                                label,
                                style: CompanyGlassTokens.textStyle(
                                  size: 14.5,
                                  weight: FontWeight.w700,
                                  color: isSelected
                                      ? Colors.white
                                      : CompanyGlassTokens.ink,
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),

                      // If Custom selected, show clean custom amount input:
                      if (selectedOption == 'Custom') ...[
                        const SizedBox(height: 10),
                        Container(
                          height: 42,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0F9FF),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFF0EA5E9), width: 1.2),
                          ),
                          child: TextField(
                            controller: customAmountController,
                            keyboardType: TextInputType.number,
                            autofocus: true,
                            onChanged: (_) => setModalState(() {}),
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF0F172A),
                            ),
                            decoration: const InputDecoration(
                              hintText: 'Type custom amount (e.g. 200, 350)',
                              hintStyle: TextStyle(
                                fontSize: 12.5,
                                color: Color(0xFF94A3B8),
                                fontWeight: FontWeight.w500,
                              ),
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(vertical: 10),
                            ),
                          ),
                        ),
                      ],

                      const SizedBox(height: 14),

                      // Note Input
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: TextField(
                          controller: noteController,
                          maxLines: 1,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF0F172A),
                          ),
                          decoration: const InputDecoration(
                            hintText: 'Add a note (optional)...',
                            hintStyle: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF64748B),
                            ),
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(vertical: 9),
                          ),
                        ),
                      ),

                      // Merchant Choice: Require Frontlly Token Toggle
                      GestureDetector(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setModalState(() {
                            requireTokens = !requireTokens;
                          });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.only(top: 12),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: requireTokens ? const Color(0xFFF0F9FF) : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: requireTokens ? const Color(0xFFBAE6FD) : const Color(0xFFE2E8F0),
                              width: 1.2,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: requireTokens ? const Color(0xFF0284C7) : const Color(0xFF94A3B8),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(
                                  requireTokens ? Icons.lock_rounded : Icons.lock_open_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Require Frontlly Token',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFF0F172A),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      requireTokens
                                          ? 'Customer locks tokens to guarantee in-store pickup.'
                                          : 'Customer confirms directly without locking tokens.',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFF64748B),
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              // Modern, sleek custom toggle switch
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                width: 44,
                                height: 24,
                                padding: const EdgeInsets.all(2.5),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(100),
                                  color: requireTokens ? const Color(0xFF0284C7) : const Color(0xFFCBD5E1),
                                ),
                                child: AnimatedAlign(
                                  duration: const Duration(milliseconds: 200),
                                  curve: Curves.easeInOut,
                                  alignment: requireTokens ? Alignment.centerRight : Alignment.centerLeft,
                                  child: Container(
                                    width: 19,
                                    height: 19,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.white,
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.15),
                                          blurRadius: 3,
                                          offset: const Offset(0, 1),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Action Buttons (Modern, Refined, Professional)
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 48,
                              child: OutlinedButton(
                                onPressed: () => Navigator.pop(ctx),
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  side: const BorderSide(color: Colors.white),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(24),
                                  ),
                                  padding: EdgeInsets.zero,
                                ),
                                child: Text(
                                  'Cancel',
                                  style: CompanyGlassTokens.textStyle(
                                    size: 14.5,
                                    weight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: SizedBox(
                              height: 48,
                              child: ElevatedButton(
                                onPressed: () async {
                                  if (selectedOption == 'Custom' && customText.isEmpty) {
                                    CustomSnackBar.show(
                                      context: context,
                                      message: 'Please enter a custom amount',
                                      isError: true,
                                    );
                                    return;
                                  }
                                  Navigator.pop(ctx);
                                  final int? orderId = orderMsg['id'] is int ? orderMsg['id'] : int.tryParse(orderMsg['id']?.toString() ?? '');
                                  if (orderId != null && orderMsg['order_status'] == 'pending') {
                                    await ApiService.updateOrderStatus(orderId, 'accepted');
                                  }
                                  await _sendBillMessage(
                                    amount: effectiveAmount,
                                    note: noteController.text.trim(),
                                    allItems: extractedItems,
                                    itemAvailability: itemAvailability,
                                    orderId: orderId,
                                    requireTokens: requireTokens,
                                  );
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: CompanyGlassTokens.blue,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  shadowColor: Colors.transparent,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(24),
                                  ),
                                  padding: EdgeInsets.zero,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.send_rounded, size: 15),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Send $effectiveAmount',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.2,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _sendBillMessage({
    required String amount,
    required String note,
    required List<String> allItems,
    required Map<int, bool> itemAvailability,
    int? orderId,
    bool requireTokens = true,
  }) async {
    final buffer = StringBuffer();
    buffer.writeln('Order Bill & Price');
    buffer.writeln('Total Amount: $amount');
    if (!requireTokens) {
      buffer.writeln('Tokens: Waived (Direct Order)');
    }
    if (allItems.isNotEmpty) {
      buffer.writeln('Items:');
      for (int i = 0; i < allItems.length; i++) {
        final item = allItems[i];
        final isAvail = itemAvailability[i] ?? true;
        if (isAvail) {
          buffer.writeln('• $item');
        } else {
          buffer.writeln('• $item (Unavailable)');
        }
      }
    }
    if (note.isNotEmpty) {
      buffer.writeln('Note: $note');
    }
    if (orderId != null && orderId > 0) {
      buffer.writeln('[ref:#$orderId]');
    }
    if (!requireTokens) {
      buffer.writeln('[token_lock:waived]');
    }

    _textController.text = buffer.toString().trim();
    await _sendMessage();
  }

  Widget _buildMessageBubble(dynamic msg, bool isMe) {
    final msgId = msg['id'] is int ? msg['id'] : int.tryParse(msg['id']?.toString() ?? '') ?? 0;
    _messageKeys[msgId] ??= GlobalKey();

    final localAudioPath = msg['local_audio_path']?.toString();
    final audioUrl = msg['audio_url']?.toString();
    final hasAudio = (audioUrl != null && audioUrl.isNotEmpty) || (localAudioPath != null && localAudioPath.isNotEmpty);

    final localFilePath = msg['local_file_path']?.toString();
    final rawImageUrl = msg['image_url']?.toString() ??
        msg['image']?.toString() ??
        msg['image_file']?.toString() ??
        msg['photo']?.toString() ??
        msg['media_url']?.toString() ??
        msg['file']?.toString();
    final imageUrl = (rawImageUrl != null && rawImageUrl.isNotEmpty) ? _getMediaUrl(rawImageUrl) : null;
    final hasImage = (imageUrl != null && imageUrl.isNotEmpty) || (localFilePath != null && localFilePath.isNotEmpty);

    final textContent = msg['text_content']?.toString() ?? '';
    final replyData = _parseReplyData(textContent);
    final cleanText = replyData != null ? replyData['cleanText'] as String : textContent;
    final isOrder = _isOrderMessage(textContent) || _isOrderMessage(cleanText);
    final isBill = _isBillMessage(textContent) || _isBillMessage(cleanText);
    final bool isHighlighted = _highlightedMessageId == msg['id'];

    if (isBill) {
      final bool isTokensWaived = msg['requires_token_lock'] == false ||
          textContent.contains('[token_lock:waived]') ||
          textContent.contains('Tokens: Waived') ||
          textContent.contains('Tokens: none');
      final bool isCustomerConfirmed = isTokensWaived ||
          msg['is_customer_confirmed'] == true ||
          msg['is_customer_confirmed'] == 1 ||
          msg['is_customer_confirmed']?.toString() == 'true' ||
          msg['order_status'] == 'confirmed' ||
          msg['order_status'] == 'packed' ||
          msg['order_status'] == 'ready' ||
          msg['order_status'] == 'delivered' ||
          msg['order_status'] == 'forfeited' ||
          msg['order_status'] == 'cancelled_forfeited';

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            key: _messageKeys[msgId],
            child: _buildBillTile(msg, isMe),
          ),
          if (isCustomerConfirmed)
            _buildOrderStatusEventCard(msg, cleanText),
        ],
      );
    }

    if (_isSupplierConnectionEvent(cleanText)) {
      return Container(
        key: _messageKeys[msgId],
        child: _buildSupplierConnectionCard(msg, cleanText, isMe),
      );
    }

    if (_isOrderStatusEvent(cleanText)) {
      return Container(
        key: _messageKeys[msgId],
        child: _buildOrderStatusEventCard(msg, cleanText),
      );
    }

    // Standalone Image Message (No bulky colored bubble)
    if (hasImage) {
      return _buildImageStandaloneBubble(
        msg: msg,
        isMe: isMe,
        imageUrl: imageUrl,
        localFilePath: localFilePath,
        textContent: textContent,
        msgId: msgId,
        isHighlighted: isHighlighted,
      );
    }

    return GestureDetector(
      key: _messageKeys[msgId],
      onLongPress: () {
        _showMessageContextMenu(msg, isMe);
      },
      child: Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.78,
          ),
          decoration: BoxDecoration(
            color: isHighlighted
                ? CompanyGlassTokens.softBlue
                : (isOrder
                    ? null
                    : (isMe ? CompanyGlassTokens.blue : null)),
            gradient: (!isHighlighted && (isOrder || !isMe))
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xF5FFFFFF), Color(0xDEFFFFFF)],
                  )
                : null,
            border: isHighlighted
                ? Border.all(color: CompanyGlassTokens.blue, width: 2.0)
                : (!isMe || isOrder
                    ? Border.all(color: Colors.white, width: 1.2)
                    : null),
            borderRadius: isOrder
                ? BorderRadius.circular(24)
                : BorderRadius.only(
                    topLeft: const Radius.circular(20),
                    topRight: const Radius.circular(20),
                    bottomLeft: Radius.circular(isMe ? 20 : 6),
                    bottomRight: Radius.circular(isMe ? 6 : 20),
                  ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14141E3C),
                blurRadius: 14,
                offset: Offset(0, 5),
              ),
            ],
          ),
          child: hasAudio
              ? Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 24),
                      child: Column(
                        crossAxisAlignment: isMe
                            ? CrossAxisAlignment.end
                            : CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (textContent.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8.0),
                              child: Text(
                                textContent,
                                style: TextStyle(
                                  fontSize: 15,
                                  height: 1.35,
                                  color: isMe
                                      ? const Color(0xFF1E293B)
                                      : (isOrder ? const Color(0xFF1E293B) : Colors.white),
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                            ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              InkWell(
                                onTap: () {
                                  if (localAudioPath != null) {
                                    _playAudioLocal(localAudioPath, durationSeconds: msg['duration']);
                                  } else if (audioUrl != null) {
                                    _playAudio(audioUrl, durationSeconds: msg['duration']);
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: !isMe
                                        ? CompanyGlassTokens.softBlue
                                        : Colors.white.withValues(alpha: 0.22),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    _currentlyPlayingUrl == (localAudioPath ?? audioUrl)
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    color: !isMe
                                        ? CompanyGlassTokens.blue
                                        : Colors.white,
                                    size: 26,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Builder(
                                builder: (ctx) {
                                  double dynamicWidth =
                                      100.0 + ((msg['duration'] ?? 0) * 3.5);
                                  double maxWidth =
                                      MediaQuery.of(context).size.width * 0.55;
                                  if (dynamicWidth > maxWidth)
                                    dynamicWidth = maxWidth;

                                  return SizedBox(
                                    width: dynamicWidth,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Builder(
                                          builder: (ctx) {
                                            List<double> wf = [];
                                            if (msg['waveform'] != null) {
                                              try {
                                                final dynamic parsed =
                                                    (msg['waveform'] is String)
                                                    ? jsonDecode(
                                                        msg['waveform'],
                                                      )
                                                    : msg['waveform'];
                                                wf = List<double>.from(
                                                  (parsed as List).map(
                                                    (e) =>
                                                        (e as num).toDouble(),
                                                  ),
                                                );
                                              } catch (e) {}
                                            }
                                            double progress =
                                                (_currentlyPlayingUrl == (localAudioPath ?? audioUrl))
                                                ? _playbackProgress
                                                : 0.0;
                                            return AudioWaveformWidget(
                                              waveforms: wf,
                                              progress: progress,
                                              activeColor: !isMe
                                                  ? CompanyGlassTokens.blue
                                                  : Colors.white,
                                              inactiveColor: !isMe
                                                  ? const Color(0xFFCBD5E1)
                                                  : Colors.white.withValues(alpha: 0.4),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: _buildTimeRow(msg, isMe, isOrder, hasAudio),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (replyData != null)
                      _buildQuotedReplyBox(replyData: replyData, isMe: isMe),
                    Wrap(
                      alignment: WrapAlignment.end,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      spacing: 8,
                      children: [
                        if (cleanText.isNotEmpty)
                          isOrder
                              ? Container(
                                  width: double.infinity,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      _buildOrderDetailsSection(msg, cleanText),
                                  if (widget.senderType == 'company' &&
                                      !_isExecutiveOrB2BChat &&
                                      (widget.executiveId == null || widget.executiveId == 0) &&
                                      msg['order_status'] == 'accepted' &&
                                      !_hasBillForOrder(msg))
                                    Padding(
                                       padding: const EdgeInsets.only(top: 12),
                                       child: SizedBox(
                                         width: double.infinity,
                                         child: ElevatedButton(
                                           onPressed: () => _showSendBillModal(msg),
                                           style: ElevatedButton.styleFrom(
                                             backgroundColor: CompanyGlassTokens.blue,
                                             foregroundColor: Colors.white,
                                             elevation: 0,
                                             padding: const EdgeInsets.symmetric(vertical: 13),
                                             shape: RoundedRectangleBorder(
                                               borderRadius: BorderRadius.circular(24),
                                             ),
                                           ),
                                           child: Text(
                                             'Send order bill',
                                             style: CompanyGlassTokens.textStyle(
                                               size: 14,
                                               weight: FontWeight.w700,
                                               color: Colors.white,
                                             ),
                                           ),
                                         ),
                                       ),
                                     ),
                                  if (!isMe &&
                                      msg['order_status'] == 'pending')
                                    Padding(
                                      padding: const EdgeInsets.only(top: 14),
                                      child: Column(
                                        children: [
                                          if (_isExecutiveOrB2BChat)
                                            SizedBox(
                                              width: double.infinity,
                                              child: ElevatedButton(
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: CompanyGlassTokens.green,
                                                  foregroundColor: Colors.white,
                                                  elevation: 0,
                                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius: BorderRadius.circular(24),
                                                  ),
                                                ),
                                                onPressed: () async {
                                                  final int? orderId = msg['id'] is int
                                                      ? msg['id']
                                                      : int.tryParse(msg['id']?.toString() ?? '');
                                                  if (orderId != null) {
                                                    await ApiService.updateOrderStatus(orderId, 'accepted');
                                                    _loadMessages();
                                                  }
                                                },
                                                child: Text(
                                                  'Accept order',
                                                  style: CompanyGlassTokens.textStyle(
                                                    size: 14.5,
                                                    weight: FontWeight.w700,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                            )
                                          else
                                            SizedBox(
                                              width: double.infinity,
                                              child: ElevatedButton(
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: CompanyGlassTokens.blue,
                                                  foregroundColor: Colors.white,
                                                  elevation: 0,
                                                  padding: const EdgeInsets.symmetric(vertical: 13),
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius: BorderRadius.circular(24),
                                                  ),
                                                ),
                                                onPressed: () {
                                                  if (mounted &&
                                                      (widget.executiveId == null || widget.executiveId == 0) &&
                                                      widget.senderType == 'company') {
                                                    _showSendBillModal(msg);
                                                  }
                                                },
                                                child: Text(
                                                  'View order',
                                                  style: CompanyGlassTokens.textStyle(
                                                    size: 14.5,
                                                    weight: FontWeight.w700,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          const SizedBox(height: 8),
                                          SizedBox(
                                            width: double.infinity,
                                            child: OutlinedButton(
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor: CompanyGlassTokens.red,
                                                side: const BorderSide(
                                                  color: CompanyGlassTokens.red,
                                                ),
                                                padding: const EdgeInsets.symmetric(vertical: 13),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius: BorderRadius.circular(24),
                                                ),
                                              ),
                                              onPressed: () async {
                                                final bool? confirm = await showDialog<bool>(
                                                  context: context,
                                                  builder: (ctx) => AlertDialog(
                                                    shape: RoundedRectangleBorder(
                                                      borderRadius: BorderRadius.circular(20),
                                                    ),
                                                    title: const Row(
                                                      children: [
                                                        Icon(Icons.warning_amber_rounded, color: CompanyGlassTokens.red, size: 22),
                                                        SizedBox(width: 8),
                                                        Text('Decline Order?', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                                                      ],
                                                    ),
                                                    content: const Text(
                                                      'Are you sure you want to decline this order?',
                                                      style: TextStyle(fontSize: 14, color: Color(0xFF475569)),
                                                    ),
                                                    actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                                    actions: [
                                                      TextButton(
                                                        onPressed: () => Navigator.pop(ctx, false),
                                                        child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
                                                      ),
                                                      ElevatedButton(
                                                        style: ElevatedButton.styleFrom(
                                                          backgroundColor: CompanyGlassTokens.red,
                                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                                          elevation: 0,
                                                        ),
                                                        onPressed: () => Navigator.pop(ctx, true),
                                                        child: const Text('Decline', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                                                      ),
                                                    ],
                                                  ),
                                                );
                                                if (confirm == true) {
                                                  final int? orderId = msg['id'] is int
                                                      ? msg['id']
                                                      : int.tryParse(msg['id']?.toString() ?? '');
                                                  if (orderId != null) {
                                                    await ApiService.updateOrderStatus(
                                                      orderId,
                                                      'declined',
                                                    );
                                                    _loadMessages();
                                                  }
                                                }
                                              },
                                              child: Text(
                                                'Decline',
                                                style: CompanyGlassTokens.textStyle(
                                                  size: 14.5,
                                                  weight: FontWeight.w700,
                                                  color: CompanyGlassTokens.red,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            )
                          : Padding(
                              padding: const EdgeInsets.only(bottom: 2),
                              child: Text(
                                cleanText,
                                style: CompanyGlassTokens.textStyle(
                                  size: 14.5,
                                  height: 1.38,
                                  weight: FontWeight.w500,
                                  color: (isMe && !isOrder)
                                      ? Colors.white
                                      : CompanyGlassTokens.ink,
                                ),
                              ),
                            ),
                    _buildTimeRow(msg, isMe, isOrder, hasAudio),
                  ],
                ),
              ],
            ),
        ),
      ),
    );
  }

  String _formatTime(String? timestamp) {
    if (timestamp == null) return '';
    try {
      final date = DateTime.parse(timestamp).toLocal();
      return "${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}";
    } catch (e) {
      return '';
    }
  }

  String _formatDuration(int seconds) {
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }


  Widget _buildMessageInput() {
    return SafeArea(
      top: false,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // WhatsApp Tooltip: "Hold to record, release to send"
          if (_showMicAlert)
            Positioned(
              top: -42,
              right: 16,
              child: AnimatedOpacity(
                opacity: _showMicAlert ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 200),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E293B),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.2),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.mic_rounded, size: 14, color: Colors.white),
                      SizedBox(width: 6),
                      Text(
                        'Hold to record, release to send',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Lock Indicator when holding down and recording
          if (_isRecording && !_isRecordingLocked)
            Positioned(
              top: -65,
              right: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.12),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.lock_outline_rounded, size: 16, color: Color(0xFF64748B)),
                    SizedBox(height: 2),
                    Icon(Icons.keyboard_arrow_up_rounded, size: 14, color: Color(0xFF94A3B8)),
                  ],
                ),
              ),
            ),

          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                alignment: Alignment.bottomCenter,
                child: (_isProductSearchMode && _canUseEndUserQuickOrder)
                    ? _buildQuickOrderResultsPanel()
                    : const SizedBox.shrink(),
              ),
              if (_replyingToMessage != null && !_isProductSearchMode)
                _buildReplyPreviewBar(),
              Container(
                margin: const EdgeInsets.only(
                  left: 14,
                  right: 14,
                  bottom: 12,
                  top: 0,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xF5FFFFFF), Color(0xDBFFFFFF)],
                  ),
                  borderRadius:
                      (_replyingToMessage != null && !_isProductSearchMode)
                          ? const BorderRadius.vertical(
                              bottom: Radius.circular(30),
                            )
                          : BorderRadius.circular(32),
                  border: Border.all(
                    color: _isRecording
                        ? CompanyGlassTokens.red.withValues(alpha: 0.5)
                        : Colors.white,
                    width: 1.2,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x1A141E3C),
                      blurRadius: 20,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: _isProductSearchMode
                    ? _buildProductSearchInputRow()
                    : _previewAudioPath != null
                    ? Row(
                        children: [
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              color: Colors.redAccent,
                            ),
                            onPressed: () {
                              HapticFeedback.mediumImpact();
                              final file = File(_previewAudioPath!);
                              if (file.existsSync()) file.deleteSync();
                              setState(() => _previewAudioPath = null);
                            },
                          ),
                          Expanded(
                            child: Container(
                              height: 48,
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(24),
                              ),
                              child: Row(
                                children: [
                                  IconButton(
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    icon: Icon(
                                      _currentlyPlayingUrl == _previewAudioPath
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                      color: const Color(0xFF0284C7),
                                    ),
                                    onPressed: () {
                                      _playAudioLocal(
                                        _previewAudioPath!,
                                        durationSeconds: _recordDurationSeconds,
                                      );
                                    },
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8.0,
                                      ),
                                      child: AudioWaveformWidget(
                                        waveforms: _recordedAmplitudes,
                                        progress:
                                            _currentlyPlayingUrl == _previewAudioPath
                                                ? _playbackProgress
                                                : 0.0,
                                        activeColor: const Color(0xFF0284C7),
                                        inactiveColor: const Color(0xFFBAE6FD),
                                      ),
                                    ),
                                  ),
                                  Text(
                                    _formatDuration(_recordDurationSeconds),
                                    style: const TextStyle(
                                      color: Color(0xFF0F172A),
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () async {
                              HapticFeedback.mediumImpact();
                              SystemSound.play(SystemSoundType.click);
                              await _sendMessage(audioFilePath: _previewAudioPath);
                              setState(() => _previewAudioPath = null);
                            },
                            child: Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [Color(0xFF0EA5E9), Color(0xFF0284C7)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFF0284C7).withValues(alpha: 0.35),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.send_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          if (_isRecording)
                            Expanded(
                              child: Container(
                                  height: 48,
                                  padding: const EdgeInsets.symmetric(horizontal: 14),
                                  decoration: BoxDecoration(
                                    color: _isRecordingLocked
                                        ? const Color(0xFFE0F2FE)
                                        : Colors.red.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(24),
                                    border: Border.all(
                                      color: _isRecordingLocked
                                          ? const Color(0xFFBAE6FD)
                                          : Colors.red.withValues(alpha: 0.2),
                                    ),
                                  ),
                                child: Row(
                                  children: [
                                    if (_isRecordingLocked)
                                      IconButton(
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                          color: Colors.redAccent,
                                          size: 22,
                                        ),
                                        onPressed: () => _stopRecording(cancel: true),
                                      )
                                    else
                                      const Icon(
                                        Icons.fiber_manual_record_rounded,
                                        color: Colors.red,
                                        size: 16,
                                      ),
                                    const SizedBox(width: 6),
                                    Text(
                                      _formatDuration(_recordDurationSeconds),
                                      style: TextStyle(
                                        color: _isRecordingLocked
                                            ? const Color(0xFF0284C7)
                                            : Colors.red,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Container(
                                        height: 26,
                                        padding: const EdgeInsets.symmetric(horizontal: 4),
                                        child: AudioWaveformWidget(
                                          waveforms: _recordedAmplitudes.isNotEmpty
                                              ? _recordedAmplitudes
                                              : List.filled(24, 0.1),
                                          progress: 1.0,
                                          isLive: true,
                                          activeColor: _isRecordingLocked
                                              ? const Color(0xFF0284C7)
                                              : const Color(0xFFEF4444),
                                          inactiveColor: _isRecordingLocked
                                              ? const Color(0xFFBAE6FD)
                                              : const Color(0xFFEF4444).withValues(alpha: 0.3),
                                        ),
                                      ),
                                    ),
                                    if (_isRecordingLocked)
                                      IconButton(
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        icon: const Icon(
                                          Icons.pause_circle_rounded,
                                          color: Color(0xFF0284C7),
                                          size: 24,
                                        ),
                                        onPressed: () => _stopRecording(cancel: false),
                                      )
                                    else
                                      Transform.translate(
                                        offset: Offset(_dragOffset.clamp(-60.0, 0.0), 0),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.chevron_left_rounded,
                                              color: Color(0xFF94A3B8),
                                              size: 16,
                                            ),
                                            Text(
                                              'Slide to cancel',
                                              style: TextStyle(
                                                color: const Color(0xFF64748B).withValues(
                                                  alpha: (1.0 - (_dragOffset.abs() / 60.0)).clamp(0.2, 1.0),
                                                ),
                                                fontSize: 11,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            )
                          else
                            Expanded(
                              child: Row(
                                children: [
                                  const SizedBox(width: 2),
                                  GestureDetector(
                                    onTap: _pickImage,
                                    child: Container(
                                      width: 38,
                                      height: 38,
                                      decoration: const BoxDecoration(
                                        color: CompanyGlassTokens.softBlue,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.photo_outlined,
                                        color: CompanyGlassTokens.blue,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                  if (_canUseEndUserQuickOrder) ...[
                                    const SizedBox(width: 6),
                                    _buildInlineChatBarCartButton(),
                                  ],
                                  Expanded(
                                    child: TextField(
                                      controller: _textController,
                                      focusNode: _inputFocusNode,
                                      style: CompanyGlassTokens.textStyle(
                                        size: 15,
                                      ),
                                      decoration: InputDecoration(
                                        hintText: 'Message',
                                        hintStyle: CompanyGlassTokens.textStyle(
                                          size: 14.5,
                                          color: CompanyGlassTokens.subtle,
                                        ),
                                        border: InputBorder.none,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 11,
                                        ),
                                      ),
                                      onChanged: (val) {
                                        _onUserTyping();
                                        setState(() {});
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          const SizedBox(width: 8),
                          if (_isRecordingLocked)
                            GestureDetector(
                              onTap: () => _stopRecording(sendDirectly: true),
                              child: Container(
                                width: 48,
                                height: 48,
                                decoration: const BoxDecoration(
                                  color: CompanyGlassTokens.blue,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.send_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                            )
                          else
                            GestureDetector(
                              onTapDown: (_) {
                                if (_textController.text.isEmpty) {
                                  HapticFeedback.vibrate();
                                  SystemSound.play(SystemSoundType.click);
                                }
                              },
                              onLongPressDown: (_) {
                                if (_textController.text.isEmpty) {
                                  HapticFeedback.vibrate();
                                  SystemSound.play(SystemSoundType.click);
                                }
                              },
                              onLongPressStart: (_) {
                                if (_textController.text.isEmpty) {
                                  _startRecording();
                                }
                              },
                              onLongPressMoveUpdate: (details) {
                                if (_isRecording && !_isRecordingLocked) {
                                  if (details.localOffsetFromOrigin.dy < -50) {
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      _isRecordingLocked = true;
                                    });
                                  } else if (details.localOffsetFromOrigin.dx < 0) {
                                    setState(() {
                                      _dragOffset = details.localOffsetFromOrigin.dx;
                                    });
                                    if (details.localOffsetFromOrigin.dx < -80) {
                                      _stopRecording(cancel: true);
                                    }
                                  }
                                }
                              },
                              onLongPressEnd: (_) {
                                if (_textController.text.isEmpty &&
                                    _isRecording &&
                                    !_isRecordingLocked) {
                                  _stopRecording(sendDirectly: true);
                                }
                              },
                              onLongPressCancel: () {
                                if (_textController.text.isEmpty &&
                                    _isRecording &&
                                    !_isRecordingLocked) {
                                  _stopRecording(cancel: true);
                                }
                              },
                              onTap: () {
                                if (_textController.text.isNotEmpty) {
                                  _sendMessage();
                                } else {
                                  HapticFeedback.selectionClick();
                                  setState(() => _showMicAlert = true);
                                  Future.delayed(const Duration(seconds: 2), () {
                                    if (mounted) setState(() => _showMicAlert = false);
                                  });
                                }
                              },
                              child: AnimatedScale(
                                scale: _isRecording ? 1.25 : 1.0,
                                duration: const Duration(milliseconds: 150),
                                curve: Curves.easeOutBack,
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: _isRecording
                                        ? CompanyGlassTokens.red
                                        : CompanyGlassTokens.blue,
                                    shape: BoxShape.circle,
                                  ),
                                  child: _isSending
                                      ? const Center(
                                          child: SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          ),
                                        )
                                      : Icon(
                                          _textController.text.isNotEmpty
                                              ? Icons.send_rounded
                                              : (_isRecording
                                                  ? Icons.mic_rounded
                                                  : Icons.mic_none_rounded),
                                          color: Colors.white,
                                          size: 22,
                                        ),
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Helper methods for Reply and Typing ──────────────────────────────────
  void _onUserTyping() {
    _typingDebounceTimer?.cancel();
    _typingDebounceTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() {});
    });
  }

  void _setReplyingTo(dynamic msg) {
    HapticFeedback.selectionClick();
    setState(() {
      _replyingToMessage = msg is Map<String, dynamic> ? msg : Map<String, dynamic>.from(msg);
    });
    FocusScope.of(context).requestFocus(_inputFocusNode);
  }

  String _getReplySenderName(dynamic msg) {
    if (msg == null) return 'Message';
    final isMe = msg['sender_type'] == widget.senderType;
    if (isMe) return 'You';
    return widget.titleName;
  }

  String _getReplyPreviewText(dynamic msg) {
    if (msg == null) return '';
    final localAudioPath = msg['local_audio_path']?.toString();
    final audioUrl = msg['audio_url']?.toString();
    final hasAudio = (audioUrl != null && audioUrl.isNotEmpty) || (localAudioPath != null && localAudioPath.isNotEmpty);
    if (hasAudio) return 'Voice message';

    final rawImageUrl = msg['image_url']?.toString() ?? msg['image']?.toString() ?? msg['local_file_path']?.toString();
    final hasImage = rawImageUrl != null && rawImageUrl.isNotEmpty;
    if (hasImage) {
      final caption = msg['text_content']?.toString() ?? '';
      return caption.isNotEmpty ? caption : 'Photo';
    }

    final text = msg['text_content']?.toString() ?? '';
    if (_isOrderMessage(text)) return 'Order Details';
    if (_isBillMessage(text)) return 'Order Bill';

    if (text.startsWith('[reply:')) {
      final closeIdx = text.indexOf(']\n');
      if (closeIdx != -1) {
        return text.substring(closeIdx + 2);
      }
    }
    return text.isNotEmpty ? text : 'Message';
  }

  Map<String, dynamic>? _parseReplyData(String textContent) {
    if (!textContent.startsWith('[reply:')) return null;
    final closeIdx = textContent.indexOf(']\n');
    if (closeIdx == -1) return null;
    final tagContent = textContent.substring(7, closeIdx);
    final parts = tagContent.split('|');
    if (parts.isEmpty) return null;
    final id = int.tryParse(parts[0]) ?? 0;
    final sender = parts.length > 1 ? parts[1] : 'Reply';
    final preview = parts.length > 2 ? parts.sublist(2).join('|') : '';
    final cleanText = textContent.substring(closeIdx + 2);
    return {
      'id': id,
      'sender': sender,
      'preview': preview,
      'cleanText': cleanText,
    };
  }

  Widget _buildQuotedReplyBox({
    required Map<String, dynamic> replyData,
    required bool isMe,
  }) {
    final quotedId = replyData['id'] is int ? replyData['id'] as int : int.tryParse(replyData['id'].toString()) ?? 0;
    final sender = replyData['sender']?.toString() ?? 'Reply';
    final preview = replyData['preview']?.toString() ?? '';

    return GestureDetector(
      onTap: () {
        if (quotedId > 0) {
          _scrollToMessage(quotedId);
        }
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isMe ? const Color(0xFFF1F5F9) : Colors.black.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
          border: Border(
            left: BorderSide(
              color: isMe ? const Color(0xFF0284C7) : Colors.white,
              width: 3.5,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.reply_rounded,
                  size: 13,
                  color: isMe ? const Color(0xFF0284C7) : Colors.white.withValues(alpha: 0.9),
                ),
                const SizedBox(width: 4),
                Text(
                  sender,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: isMe ? const Color(0xFF0284C7) : Colors.white,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              preview,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: isMe ? const Color(0xFF475569) : Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReplyPreviewBar() {
    if (_replyingToMessage == null) return const SizedBox.shrink();

    final senderName = _getReplySenderName(_replyingToMessage);
    final previewText = _getReplyPreviewText(_replyingToMessage);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xFF0284C7),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.reply_rounded,
                      size: 14,
                      color: Color(0xFF0284C7),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Replying to $senderName',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0284C7),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  previewText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF64748B),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _replyingToMessage = null);
            },
            child: Container(
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFCBD5E1), width: 1.0),
              ),
              child: const Icon(
                Icons.close_rounded,
                size: 16,
                color: Color(0xFF64748B),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _wrapSwipeToReply({
    required Widget child,
    required dynamic message,
    required bool isMe,
  }) {
    if (widget.isReadOnly) return child;
    final msgId = message['id'] ?? message['temp_id'] ?? 0;
    return Dismissible(
      key: ValueKey('swipe-reply-$msgId'),
      direction: DismissDirection.startToEnd,
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.15,
      },
      confirmDismiss: (direction) async {
        _setReplyingTo(message);
        return false;
      },
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 16),
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: const Color(0xFFE0F2FE),
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFFBAE6FD), width: 1.2),
          ),
          child: const Icon(
            Icons.reply_rounded,
            color: Color(0xFF0284C7),
            size: 20,
          ),
        ),
      ),
      child: child,
    );
  }

  void _showMessageContextMenu(dynamic msg, bool isMe) {
    HapticFeedback.heavyImpact();
    final text = msg['text_content']?.toString() ?? '';
    final replyData = _parseReplyData(text);
    final cleanText = replyData != null ? replyData['cleanText'] as String : text;
    final hasText = cleanText.trim().isNotEmpty && !cleanText.startsWith('[ref:#');
    final bool isOrder = _isOrderMessage(text) || _isOrderMessage(cleanText);
    final bool isBill = _isBillMessage(text) || _isBillMessage(cleanText);
    final bool isStatusEvent = _isOrderStatusEvent(text) || _isOrderStatusEvent(cleanText);
    final bool isOrderOrBill = isOrder || isBill || isStatusEvent;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header preview
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 3.5,
                        height: 32,
                        decoration: BoxDecoration(
                          color: const Color(0xFF0284C7),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _getReplySenderName(msg),
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0284C7),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _getReplyPreviewText(msg),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                if (!widget.isReadOnly)
                  ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.reply_rounded, color: Color(0xFF0284C7), size: 20),
                    ),
                    title: const Text(
                      'Reply',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: Color(0xFF0F172A)),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      _setReplyingTo(msg);
                    },
                  ),

                if (hasText)
                  ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.copy_rounded, color: Color(0xFF475569), size: 20),
                    ),
                    title: const Text(
                      'Copy Text',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: Color(0xFF0F172A)),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      Clipboard.setData(ClipboardData(text: cleanText));
                      CustomSnackBar.show(
                        context: context,
                        message: 'Message copied to clipboard',
                        isError: false,
                      );
                    },
                  ),

                if (isMe && !widget.isReadOnly && !_isExecutive && widget.senderType != 'executive' && (msg is! Map || msg['sender_type'] != 'executive') && !isOrderOrBill)
                  ListTile(
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626), size: 20),
                    ),
                    title: const Text(
                      'Delete Message',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: Color(0xFFDC2626)),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      if (msg is Map && msg['messages'] is List) {
                        _showDeleteGroupedImagesDialog(msg['messages'] as List);
                      } else {
                        _showDeleteMessageDialog(msg);
                      }
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTypingIndicatorBubble() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10, left: 2),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(16),
            topRight: Radius.circular(16),
            bottomRight: Radius.circular(16),
            bottomLeft: Radius.circular(4),
          ),
          border: Border.all(color: const Color(0xFFE2E8F0), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'typing',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF64748B),
              ),
            ),
            SizedBox(width: 8),
            _TypingDotsAnimation(),
          ],
        ),
      ),
    );
  }

  void _openSupplierCatalogSheet() {
    HapticFeedback.selectionClick();
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _SupplierOrderCatalogSheet(
        companyId: _companyId > 0 ? _companyId : widget.companyId,
        executiveId: _executiveId ?? widget.executiveId,
        supplierId: _supplierId ?? widget.supplierId ?? 0,
        titleName: widget.titleName,
        conversationId: _conversationId > 0 ? _conversationId : widget.conversationId,
      ),
    ).then((ordered) {
      if (ordered == true && mounted) {
        CustomSnackBar.show(
          context: context,
          message: 'Order sent successfully!',
          isError: false,
        );
        _loadMessages();
        Future.delayed(const Duration(milliseconds: 300), () {
          if (_scrollController.hasClients) {
            _scrollController.animateTo(
              0.0,
              curve: Curves.easeOut,
              duration: const Duration(milliseconds: 300),
            );
          }
        });
      }
    });
  }

  bool _isSupplierConnectionEvent(String text) {
    final t = text.trim();
    return t.startsWith('[SUPPLIER_CONNECTION_REQUEST]') ||
        t.startsWith('[SUPPLIER_ACCEPTED]') ||
        t.startsWith('[SUPPLIER_DECLINED]') ||
        t.startsWith('[SUPPLIER_DISCONNECTED]');
  }

  int get _effectiveSupplierIdentifier {
    if (_supplierUserId != null && _supplierUserId! > 0) {
      return _supplierUserId!;
    }
    if (_supplierId != null && _supplierId! > 0) return _supplierId!;
    return widget.supplierId ?? 0;
  }

  Future<void> _openDirectSupplierProfile() async {
    final ident = _effectiveSupplierIdentifier;
    if (ident <= 0) return;
    HapticFeedback.lightImpact();
    final res = await Navigator.of(context).push<String>(
      PageRouteBuilder<String>(
        transitionDuration: const Duration(milliseconds: 340),
        reverseTransitionDuration: const Duration(milliseconds: 280),
        pageBuilder: (_, _, _) => SupplierProfileScreen(
          supplierIdentifier: ident,
          initialName: (_directSupplierDetails['supplier_name'] ?? widget.titleName).toString(),
          initialLogoUrl: _contactAvatarUrl,
          initialPhone: (_directSupplierDetails['supplier_phone'] ?? _contactPhone ?? '').toString(),
          initialEmail: (_directSupplierDetails['supplier_email'] ?? '').toString(),
          initialAddress: (_directSupplierDetails['supplier_address'] ?? '').toString(),
          initialGst: (_directSupplierDetails['supplier_gst'] ?? '').toString(),
          canDisconnect: _connectionStatus == 'accepted',
        ),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          ),
          child: child,
        ),
      ),
    );
    if (res == 'disconnected' && mounted) {
      setState(() => _connectionStatus = 'disconnected');
      await _fetchContactPhone();
      await _loadMessages();
    }
  }

  Future<void> _openDirectSupplierImportScreen() async {
    final ident = _effectiveSupplierIdentifier;
    if (ident <= 0) return;
    HapticFeedback.selectionClick();
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ImportSupplierProductsScreen(
          supplierIdentifier: ident,
          supplierName: (_directSupplierDetails['supplier_name'] ?? widget.titleName).toString(),
          supplierLogoUrl: _contactAvatarUrl,
        ),
      ),
    );
    if (mounted) {
      await _fetchContactPhone();
      await _loadMessages();
    }
  }

  Future<void> _respondToConnectionRequest(String action) async {
    if (_isRespondingToRequest || _conversationId <= 0) return;
    setState(() => _isRespondingToRequest = true);
    try {
      final resp = await ApiService.respondSupplierConnectionRequest(
        conversationId: _conversationId,
        action: action,
      );
      if (!mounted) return;
      final newStatus =
          (resp['connection_status'] ?? (action == 'accept' ? 'accepted' : 'declined')).toString();
      setState(() {
        _connectionStatus = newStatus;
        _isRespondingToRequest = false;
      });
      await _loadMessages();
    } catch (e) {
      if (mounted) {
        setState(() => _isRespondingToRequest = false);
        CustomSnackBar.show(
          context: context,
          message: e.toString().replaceAll('Exception: ', ''),
          isError: true,
        );
      }
    }
  }

  Widget _buildSupplierConnectionCard(
    dynamic msg,
    String cleanText,
    bool isMe,
  ) {
    final trimmed = cleanText.trim();
    final msgStatus = (msg['order_status'] ?? _connectionStatus).toString();

    final bool isReq = trimmed.startsWith('[SUPPLIER_CONNECTION_REQUEST]');
    final bool isAcc = trimmed.startsWith('[SUPPLIER_ACCEPTED]');
    final bool isDec = trimmed.startsWith('[SUPPLIER_DECLINED]');
    final bool isDisc = trimmed.startsWith('[SUPPLIER_DISCONNECTED]');

    String displayBody = trimmed
        .replaceFirst('[SUPPLIER_CONNECTION_REQUEST]', '')
        .replaceFirst('[SUPPLIER_ACCEPTED]', '')
        .replaceFirst('[SUPPLIER_DECLINED]', '')
        .replaceFirst('[SUPPLIER_DISCONNECTED]', '')
        .trim();

    String effectiveStatus = msgStatus;
    if (isAcc) effectiveStatus = 'accepted';
    if (isDec) effectiveStatus = 'declined';
    if (isDisc) effectiveStatus = 'disconnected';
    if (isReq && _connectionStatus == 'accepted') {
      effectiveStatus = 'accepted';
    } else if (isReq && _connectionStatus == 'disconnected') {
      effectiveStatus = 'disconnected';
    } else if (isReq && _connectionStatus == 'declined') {
      effectiveStatus = 'declined';
    }

    final (Color dotColor, String statusText, String headingText) =
        switch (effectiveStatus) {
      'accepted' => (
          CompanyGlassTokens.green,
          'Accepted',
          isAcc ? 'Connection Accepted' : 'Connection Request',
        ),
      'declined' => (
          CompanyGlassTokens.red,
          'Declined',
          'Request Declined',
        ),
      'disconnected' => (
          CompanyGlassTokens.muted,
          'Disconnected',
          'Supplier Disconnected',
        ),
      _ => (
          const Color(0xFFD97706),
          'Pending',
          'Connection Request',
        ),
    };

    if (displayBody.isEmpty) {
      displayBody = effectiveStatus == 'accepted'
          ? 'Connection established. Company can now import products.'
          : 'Connection request';
    }

    final bool showSupplierActions = widget.senderType == 'supplier' &&
        isReq &&
        effectiveStatus == 'pending' &&
        _connectionStatus == 'pending';

    final bool showCompanyAddProduct = widget.senderType == 'company' &&
        effectiveStatus == 'accepted' &&
        _connectionStatus == 'accepted' &&
        (isAcc || isReq);

    return Align(
      alignment: Alignment.center,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(15),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.84,
        ),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFEBEEF3), width: 1.1),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0E141E3C),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  headingText,
                  style: CompanyGlassTokens.textStyle(
                    size: 15,
                    weight: FontWeight.w800,
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7.5,
                      height: 7.5,
                      decoration: BoxDecoration(
                        color: dotColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      statusText,
                      style: CompanyGlassTokens.textStyle(
                        size: 12.5,
                        weight: FontWeight.w700,
                        color: dotColor,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              displayBody,
              style: CompanyGlassTokens.textStyle(
                size: 13.5,
                color: CompanyGlassTokens.muted,
                height: 1.4,
              ),
            ),
            if (showSupplierActions) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isRespondingToRequest
                          ? null
                          : () => _respondToConnectionRequest('decline'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: CompanyGlassTokens.red,
                        side: BorderSide(
                          color: CompanyGlassTokens.red.withValues(alpha: 0.35),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      child: Text(
                        'Decline',
                        style: CompanyGlassTokens.textStyle(
                          size: 13.5,
                          weight: FontWeight.w700,
                          color: CompanyGlassTokens.red,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _isRespondingToRequest
                          ? null
                          : () => _respondToConnectionRequest('accept'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CompanyGlassTokens.green,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      child: _isRespondingToRequest
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              'Accept',
                              style: CompanyGlassTokens.textStyle(
                                size: 13.5,
                                weight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ],
            if (showCompanyAddProduct) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _openDirectSupplierImportScreen,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(
                    'Add product',
                    style: CompanyGlassTokens.textStyle(
                      size: 14,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CompanyGlassTokens.blue,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

