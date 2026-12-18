part of 'chat_screen.dart';

class _QuickCartEntry {
  final Product product;
  int qty;

  _QuickCartEntry({required this.product, this.qty = 1});
}

enum _QuickOrderModalStage { review, sendingSuccess }

extension _ChatQuickOrderUI on _ChatScreenState {
  bool get _canUseEndUserQuickOrder =>
      widget.senderType == 'enduser' &&
      !_isExecutive &&
      !widget.isReadOnly &&
      (_companyId > 0 || widget.companyId > 0);

  int _productKey(Product p) => p.id ?? p.name.hashCode;

  int get _quickOrderTotalItems =>
      _quickOrderCart.values.fold<int>(0, (sum, entry) => sum + entry.qty);

  Future<void> _ensureCompanyProductsLoaded() async {
    if (_hasLoadedCompanyProducts || _isLoadingCompanyProducts) return;
    _updateChatState(() => _isLoadingCompanyProducts = true);
    try {
      final cid = _companyId > 0 ? _companyId : widget.companyId;
      final fetched = await ApiService.fetchProducts(companyId: cid);
      if (mounted) {
        _updateChatState(() {
          _companyProducts = fetched;
          _hasLoadedCompanyProducts = true;
          _isLoadingCompanyProducts = false;
        });
      }
    } catch (_) {
      if (mounted) {
        _updateChatState(() => _isLoadingCompanyProducts = false);
      }
    }
  }

  void _enterProductSearchMode() {
    HapticFeedback.selectionClick();
    _updateChatState(() {
      _isProductSearchMode = true;
      _showMicAlert = false;
    });
    _ensureCompanyProductsLoaded();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _isProductSearchMode) {
        FocusScope.of(context).requestFocus(_productSearchFocusNode);
      }
    });
  }

  void _exitProductSearchMode({bool clearCart = false}) {
    HapticFeedback.lightImpact();
    _productSearchFocusNode.unfocus();
    _updateChatState(() {
      _isProductSearchMode = false;
      _productSearchController.clear();
      if (clearCart) {
        _quickOrderCart.clear();
      }
    });
  }

  void _adjustQuickCart(Product product, int delta) {
    HapticFeedback.lightImpact();
    final key = _productKey(product);
    _updateChatState(() {
      final existing = _quickOrderCart[key];
      final nextQty = (existing?.qty ?? 0) + delta;
      if (nextQty <= 0) {
        _quickOrderCart.remove(key);
      } else if (existing != null) {
        existing.qty = nextQty;
      } else {
        _quickOrderCart[key] = _QuickCartEntry(product: product, qty: nextQty);
      }
    });
  }

  List<Product> get _matchingQuickOrderProducts {
    final q = _productSearchController.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? List<Product>.from(_companyProducts)
        : _companyProducts.where((p) {
            final name = p.name.toLowerCase();
            final cat = p.category.toLowerCase();
            final unit = (p.unit ?? '').toLowerCase();
            return name.contains(q) || cat.contains(q) || unit.contains(q);
          }).toList();

    // Surface already-selected items first when query is cleared after adding
    if (q.isEmpty && _quickOrderCart.isNotEmpty) {
      filtered.sort((a, b) {
        final aSel = _quickOrderCart.containsKey(_productKey(a)) ? 0 : 1;
        final bSel = _quickOrderCart.containsKey(_productKey(b)) ? 0 : 1;
        return aSel.compareTo(bSel);
      });
    }
    return filtered;
  }

  Widget _buildInlineChatBarCartButton() {
    final totalItems = _quickOrderTotalItems;
    return GestureDetector(
      onTap: _enterProductSearchMode,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: CompanyGlassTokens.softBlue,
              shape: BoxShape.circle,
            ),
            child: Icon(
              totalItems > 0
                  ? Icons.shopping_cart_rounded
                  : Icons.shopping_cart_outlined,
              color: CompanyGlassTokens.blue,
              size: 19.5,
            ),
          ),
          if (totalItems > 0)
            Positioned(
              top: -3,
              right: -3,
              child: Container(
                constraints: const BoxConstraints(
                  minWidth: 17,
                  minHeight: 17,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 4),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: CompanyGlassTokens.blue,
                  shape: totalItems < 10 ? BoxShape.circle : BoxShape.rectangle,
                  borderRadius:
                      totalItems < 10 ? null : BorderRadius.circular(9),
                  border: Border.all(color: Colors.white, width: 1.4),
                ),
                child: Text(
                  totalItems > 99 ? '99+' : '$totalItems',
                  style: CompanyGlassTokens.textStyle(
                    size: 9.5,
                    weight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildQuickOrderResultsPanel() {
    final products = _matchingQuickOrderProducts;
    final totalItems = _quickOrderTotalItems;
    final query = _productSearchController.text.trim();

    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      constraints: const BoxConstraints(maxHeight: 232),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xF8FFFFFF), Color(0xEEEDF3FF)],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: Colors.white, width: 1.3),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1E141E3C),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Compact product count strip (clear of top chat header)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _isLoadingCompanyProducts
                          ? 'Loading products...'
                          : (query.isNotEmpty
                              ? '${products.length} product${products.length == 1 ? '' : 's'} for "$query"'
                              : '${products.length} product${products.length == 1 ? '' : 's'} available'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CompanyGlassTokens.textStyle(
                        size: 12.5,
                        weight: FontWeight.w700,
                        color: CompanyGlassTokens.muted,
                      ),
                    ),
                  ),
                  if (totalItems > 0)
                    GestureDetector(
                      onTap: _openQuickOrderConfirmPopup,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: CompanyGlassTokens.blue,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Review · $totalItems item${totalItems == 1 ? '' : 's'}',
                              style: CompanyGlassTokens.textStyle(
                                size: 12,
                                weight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(
                              Icons.arrow_forward_rounded,
                              size: 14,
                              color: Colors.white,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(
              height: 1,
              thickness: 1,
              color: CompanyGlassTokens.divider,
            ),
            if (_isLoadingCompanyProducts)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: CompanyGlassTokens.blue,
                  ),
                ),
              )
            else if (products.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 24,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: const BoxDecoration(
                        color: CompanyGlassTokens.softBlue,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.search_off_rounded,
                        color: CompanyGlassTokens.blue,
                        size: 22,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      query.isNotEmpty
                          ? 'No products match "$query"'
                          : 'No products found for this store',
                      style: CompanyGlassTokens.textStyle(
                        size: 13.5,
                        weight: FontWeight.w700,
                        color: CompanyGlassTokens.ink,
                      ),
                    ),
                  ],
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                  physics: const BouncingScrollPhysics(),
                  itemCount: products.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    return _buildQuickOrderProductRow(products[index]);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickOrderProductRow(Product product) {
    final key = _productKey(product);
    final qty = _quickOrderCart[key]?.qty ?? 0;
    final categoryText = product.category.trim().isNotEmpty
        ? product.category.trim()
        : 'General';
    final unitText = product.unit?.trim() ?? '';
    final subtitle =
        unitText.isNotEmpty ? '$categoryText · $unitText' : categoryText;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D141E3C),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: const Color(0xFFF3F6FD),
              borderRadius: BorderRadius.circular(14),
            ),
            child: _buildQuickOrderProductThumb(product),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CompanyGlassTokens.textStyle(
                    size: 14.5,
                    weight: FontWeight.w700,
                    color: CompanyGlassTokens.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: CompanyGlassTokens.textStyle(
                    size: 11.5,
                    weight: FontWeight.w500,
                    color: CompanyGlassTokens.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: qty > 0
                ? Container(
                    key: ValueKey('quick-stepper-$key'),
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: CompanyGlassTokens.blue,
                      borderRadius: BorderRadius.circular(17),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GestureDetector(
                          onTap: () => _adjustQuickCart(product, -1),
                          behavior: HitTestBehavior.opaque,
                          child: const SizedBox(
                            width: 26,
                            height: 32,
                            child: Icon(
                              Icons.remove_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                          ),
                        ),
                        Container(
                          constraints: const BoxConstraints(minWidth: 22),
                          alignment: Alignment.center,
                          child: Text(
                            '$qty',
                            style: CompanyGlassTokens.textStyle(
                              size: 13,
                              weight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        GestureDetector(
                          onTap: () => _adjustQuickCart(product, 1),
                          behavior: HitTestBehavior.opaque,
                          child: const SizedBox(
                            width: 26,
                            height: 32,
                            child: Icon(
                              Icons.add_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : GestureDetector(
                    key: ValueKey('quick-add-$key'),
                    onTap: () => _adjustQuickCart(product, 1),
                    child: Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 15),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF1FE),
                        borderRadius: BorderRadius.circular(17),
                      ),
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.add_rounded,
                            color: CompanyGlassTokens.blue,
                            size: 15,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            'Add',
                            style: CompanyGlassTokens.textStyle(
                              size: 12.5,
                              weight: FontWeight.w800,
                              color: CompanyGlassTokens.blue,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickOrderProductThumb(Product product, {double iconSize = 24}) {
    final fallback = Center(
      child: Icon(
        Product.getCategoryIcon(
          product.category.trim().isNotEmpty ? product.category : product.name,
        ),
        color: CompanyGlassTokens.blue.withValues(alpha: 0.72),
        size: iconSize,
      ),
    );

    if (product.images.isEmpty) return fallback;
    final rawPath = product.images.first.path.trim();
    if (rawPath.isEmpty) return fallback;

    final networkUrl = (rawPath.startsWith('http') ||
            rawPath.startsWith('blob:') ||
            rawPath.startsWith('data:'))
        ? rawPath
        : ((rawPath.startsWith('media/') || rawPath.startsWith('/media/'))
            ? _getMediaUrl(rawPath)
            : '');

    if (networkUrl.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Image.network(
            networkUrl,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) => fallback,
          ),
        ),
      );
    }

    if (!kIsWeb) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Image.file(
            File(rawPath),
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) => fallback,
          ),
        ),
      );
    }

    return fallback;
  }

  Widget _buildProductSearchInputRow() {
    final totalItems = _quickOrderTotalItems;
    final hasQuery = _productSearchController.text.isNotEmpty;

    return Row(
      children: [
        const SizedBox(width: 2),
        GestureDetector(
          onTap: () => _exitProductSearchMode(),
          child: Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: CompanyGlassTokens.softBlue,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.close_rounded,
              color: CompanyGlassTokens.blue,
              size: 20,
            ),
          ),
        ),
        Expanded(
          child: TextField(
            controller: _productSearchController,
            focusNode: _productSearchFocusNode,
            textInputAction: TextInputAction.search,
            onTap: () {
              if (!_productSearchFocusNode.hasFocus) {
                FocusScope.of(context).requestFocus(_productSearchFocusNode);
              }
            },
            onChanged: (_) => _updateChatState(() {}),
            style: CompanyGlassTokens.textStyle(
              size: 15,
              weight: FontWeight.w600,
              color: CompanyGlassTokens.ink,
            ),
            decoration: InputDecoration(
              hintText: 'Search product',
              hintStyle: CompanyGlassTokens.textStyle(
                size: 14.5,
                color: CompanyGlassTokens.subtle,
              ),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: CompanyGlassTokens.blue,
                size: 19,
              ),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 34,
                minHeight: 34,
              ),
              suffixIcon: hasQuery
                  ? GestureDetector(
                      onTap: () {
                        _productSearchController.clear();
                        _updateChatState(() {});
                      },
                      child: const Icon(
                        Icons.backspace_outlined,
                        size: 17,
                        color: CompanyGlassTokens.muted,
                      ),
                    )
                  : null,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 11,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () {
            if (totalItems > 0) {
              _openQuickOrderConfirmPopup();
            } else {
              HapticFeedback.selectionClick();
              CustomSnackBar.show(
                context: context,
                message: 'Tap + Add on a product above to build your order.',
                isError: false,
              );
            }
          },
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: totalItems > 0
                      ? CompanyGlassTokens.blue
                      : CompanyGlassTokens.softBlue,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  totalItems > 0
                      ? Icons.check_rounded
                      : Icons.shopping_cart_outlined,
                  color: totalItems > 0 ? Colors.white : CompanyGlassTokens.blue,
                  size: 22,
                ),
              ),
              if (totalItems > 0)
                Positioned(
                  top: -2,
                  right: -2,
                  child: Container(
                    constraints: const BoxConstraints(
                      minWidth: 19,
                      minHeight: 19,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: CompanyGlassTokens.green,
                      shape:
                          totalItems < 10 ? BoxShape.circle : BoxShape.rectangle,
                      borderRadius:
                          totalItems < 10 ? null : BorderRadius.circular(10),
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    child: Text(
                      '$totalItems',
                      style: CompanyGlassTokens.textStyle(
                        size: 10,
                        weight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _openQuickOrderConfirmPopup() async {
    if (_quickOrderCart.isEmpty) return;
    _productSearchFocusNode.unfocus();
    HapticFeedback.mediumImpact();

    final cid = _companyId > 0 ? _companyId : widget.companyId;
    int? resolvedEndUserId = _enduserId;
    if (resolvedEndUserId == null || resolvedEndUserId == 0) {
      final prefs = await SharedPreferences.getInstance();
      resolvedEndUserId = prefs.getInt('endUserId') ??
          prefs.getInt('company_buyer_enduser_id') ??
          prefs.getInt('userId');
    }

    if (!mounted) return;

    final placed = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Confirm Order',
      barrierColor: const Color(0x66141E3C),
      transitionDuration: const Duration(milliseconds: 380),
      pageBuilder: (sheetCtx, anim, secAnim) {
        return Align(
          alignment: Alignment.bottomCenter,
          child: Material(
            color: Colors.transparent,
            child: _QuickOrderConfirmationSheet(
              storeName: widget.titleName,
              companyId: cid,
              enduserId: resolvedEndUserId,
              buyerCompanyId: _buyerCompanyId,
              senderType: widget.senderType,
              initialEntries: _quickOrderCart.values
                  .map((e) => _QuickCartEntry(product: e.product, qty: e.qty))
                  .toList(),
              thumbBuilder: (p) =>
                  _buildQuickOrderProductThumb(p, iconSize: 22),
              onQuantityChanged: _adjustQuickCart,
            ),
          ),
        );
      },
      transitionBuilder: (sheetCtx, anim, secAnim, child) {
        final slideCurve = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutQuint,
          reverseCurve: Curves.easeInCubic,
        );
        final fadeCurve = CurvedAnimation(
          parent: anim,
          curve: const Interval(0.0, 0.7, curve: Curves.easeOut),
          reverseCurve: Curves.easeIn,
        );
        return FadeTransition(
          opacity: fadeCurve,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.35),
              end: Offset.zero,
            ).animate(slideCurve),
            child: child,
          ),
        );
      },
    );

    if (placed == true && mounted) {
      _exitProductSearchMode(clearCart: true);
      await _loadMessages();
      Future.delayed(const Duration(milliseconds: 120), () {
        if (mounted && _scrollController.hasClients) {
          _scrollController.animateTo(
            0.0,
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
          );
        }
      });
    }
  }

  Product? _findCompanyProductByName(String rawName) {
    final target = rawName.trim().toLowerCase();
    if (target.isEmpty || _companyProducts.isEmpty) return null;
    for (final p in _companyProducts) {
      if (p.name.trim().toLowerCase() == target) return p;
    }
    for (final p in _companyProducts) {
      final candidate = p.name.trim().toLowerCase();
      if (candidate.contains(target) || target.contains(candidate)) {
        return p;
      }
    }
    return null;
  }

  Widget _buildOrderItemThumbnail(String itemName) {
    final matched = _findCompanyProductByName(itemName);
    return Container(
      width: 38,
      height: 38,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(11),
      ),
      child: matched != null
          ? _buildQuickOrderProductThumb(matched, iconSize: 18)
          : Center(
              child: Icon(
                Product.getCategoryIcon(itemName),
                size: 18,
                color: CompanyGlassTokens.blue.withValues(alpha: 0.72),
              ),
            ),
    );
  }

  Widget _buildOrderDetailsSection(dynamic msg, String cleanText) {
    final parsedItems = <({String name, String qty})>[];
    String? noteText;

    for (final rawLine in cleanText.split('\n')) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty) continue;
      final lower = trimmed.toLowerCase();
      if (lower.startsWith('note:')) {
        final extractedNote = trimmed.substring(5).trim();
        if (extractedNote.isNotEmpty) {
          noteText = extractedNote;
        }
        continue;
      }
      if (lower.contains('new order') ||
          lower.startsWith('from:') ||
          lower.startsWith('buyer:')) {
        continue;
      }

      var cleanLine =
          trimmed.replaceFirst(RegExp(r'^[^a-zA-Z0-9]+'), '').trim();
      cleanLine =
          cleanLine.replaceAll(RegExp(r'\s*-\s*₹?[0-9,.]+\s*$'), '').trim();
      if (cleanLine.isEmpty) continue;

      var name = cleanLine;
      var qty = 'x1';
      final match = RegExp(r'\(?(x?\d+)\)?$').firstMatch(cleanLine);
      if (match != null) {
        final rawQty = match.group(1) ?? '';
        if (rawQty.isNotEmpty) {
          qty = rawQty.startsWith('x') ? rawQty : 'x$rawQty';
        }
        name = cleanLine.substring(0, match.start).trim();
      }
      parsedItems.add((name: name, qty: qty));
    }

    final status = msg['order_status']?.toString();
    final (Color statusColor, String statusLabel) = switch (status) {
      'pending' => (const Color(0xFFD97706), 'Pending'),
      'confirmed' => (CompanyGlassTokens.blue, 'Secured'),
      'packed' => (const Color(0xFFD97706), 'Packed'),
      'delivered' => (CompanyGlassTokens.green, 'Delivered'),
      'accepted' => (CompanyGlassTokens.green, 'Accepted'),
      'declined' => (CompanyGlassTokens.red, 'Declined'),
      _ => (CompanyGlassTokens.red, 'Cancelled'),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Order Details',
              style: CompanyGlassTokens.textStyle(
                size: 15.5,
                weight: FontWeight.w800,
                color: CompanyGlassTokens.ink,
              ),
            ),
            if (parsedItems.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 9.5,
                  vertical: 3.5,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F4F6),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Text(
                  '${parsedItems.length} item${parsedItems.length == 1 ? '' : 's'}',
                  style: CompanyGlassTokens.textStyle(
                    size: 11.5,
                    weight: FontWeight.w700,
                    color: CompanyGlassTokens.muted,
                  ),
                ),
              ),
          ],
        ),
        if (parsedItems.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFFAFBFD),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: const Color(0xFFEBEEF3),
                width: 1,
              ),
            ),
            child: Column(
              children: List.generate(parsedItems.length, (i) {
                final item = parsedItems[i];
                final matched = _findCompanyProductByName(item.name);
                final unitText = matched?.unit?.trim() ?? '';
                final catText = matched?.category.trim() ?? '';
                final metaText = [
                  if (catText.isNotEmpty) catText,
                  if (unitText.isNotEmpty) unitText,
                ].join(' · ');

                return Column(
                  children: [
                    if (i > 0)
                      const Divider(
                        height: 1,
                        thickness: 1,
                        color: Color(0xFFEDEFF4),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        children: [
                          _buildOrderItemThumbnail(item.name),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  style: CompanyGlassTokens.textStyle(
                                    size: 14,
                                    weight: FontWeight.w700,
                                    color: CompanyGlassTokens.ink,
                                  ),
                                ),
                                if (metaText.isNotEmpty) ...[
                                  const SizedBox(height: 1.5),
                                  Text(
                                    metaText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: CompanyGlassTokens.textStyle(
                                      size: 11,
                                      weight: FontWeight.w500,
                                      color: CompanyGlassTokens.muted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9.5,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: const Color(0xFFE5E8EE),
                                width: 1,
                              ),
                            ),
                            child: Text(
                              item.qty,
                              style: CompanyGlassTokens.textStyle(
                                size: 12.5,
                                weight: FontWeight.w800,
                                color: CompanyGlassTokens.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }),
            ),
          ),
        ],
        if (noteText != null && noteText.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              color: const Color(0xFFFAFBFD),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFFEBEEF3),
                width: 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.edit_note_rounded,
                  size: 16,
                  color: CompanyGlassTokens.muted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    noteText,
                    style: CompanyGlassTokens.textStyle(
                      size: 12.5,
                      weight: FontWeight.w500,
                      color: CompanyGlassTokens.muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (status != null) ...[
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(left: 2),
            child: _OrderStatusDotLabel(
              label: statusLabel,
              color: statusColor,
              isPulsing: status == 'pending',
            ),
          ),
        ],
      ],
    );
  }
}

class _OrderStatusDotLabel extends StatefulWidget {
  final String label;
  final Color color;
  final bool isPulsing;

  const _OrderStatusDotLabel({
    required this.label,
    required this.color,
    required this.isPulsing,
  });

  @override
  State<_OrderStatusDotLabel> createState() => _OrderStatusDotLabelState();
}

class _OrderStatusDotLabelState extends State<_OrderStatusDotLabel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void initState() {
    super.initState();
    if (widget.isPulsing) {
      _pulseController.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant _OrderStatusDotLabel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPulsing != oldWidget.isPulsing) {
      if (widget.isPulsing) {
        _pulseController.repeat();
      } else {
        _pulseController.stop();
        _pulseController.value = 0;
      }
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 14,
          height: 14,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (widget.isPulsing)
                AnimatedBuilder(
                  animation: _pulseController,
                  builder: (context, child) {
                    final t = Curves.easeOut.transform(_pulseController.value);
                    return Transform.scale(
                      scale: 1.0 + (t * 0.75),
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: widget.color.withValues(alpha: 0.36 * (1 - t)),
                          shape: BoxShape.circle,
                        ),
                      ),
                    );
                  },
                ),
              Container(
                width: 7.5,
                height: 7.5,
                decoration: BoxDecoration(
                  color: widget.color,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 6.5),
        Text(
          widget.label,
          style: CompanyGlassTokens.textStyle(
            size: 12.5,
            weight: FontWeight.w700,
            color: widget.color,
          ),
        ),
      ],
    );
  }
}

class _QuickOrderConfirmationSheet extends StatefulWidget {
  final String storeName;
  final int companyId;
  final int? enduserId;
  final int? buyerCompanyId;
  final String senderType;
  final List<_QuickCartEntry> initialEntries;
  final Widget Function(Product) thumbBuilder;
  final void Function(Product, int delta) onQuantityChanged;

  const _QuickOrderConfirmationSheet({
    required this.storeName,
    required this.companyId,
    required this.enduserId,
    required this.buyerCompanyId,
    required this.senderType,
    required this.initialEntries,
    required this.thumbBuilder,
    required this.onQuantityChanged,
  });

  @override
  State<_QuickOrderConfirmationSheet> createState() =>
      _QuickOrderConfirmationSheetState();
}

class _QuickOrderConfirmationSheetState
    extends State<_QuickOrderConfirmationSheet> {
  late final List<_QuickCartEntry> _entries = List.from(widget.initialEntries);
  final TextEditingController _noteController = TextEditingController();
  _QuickOrderModalStage _stage = _QuickOrderModalStage.review;
  bool _isSubmitting = false;

  int get _totalItems => _entries.fold<int>(0, (sum, e) => sum + e.qty);

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  void _updateEntryQty(int index, int delta) {
    HapticFeedback.lightImpact();
    final entry = _entries[index];
    widget.onQuantityChanged(entry.product, delta);
    setState(() {
      final next = entry.qty + delta;
      if (next <= 0) {
        _entries.removeAt(index);
      } else {
        entry.qty = next;
      }
    });
    if (_entries.isEmpty && mounted) {
      Navigator.of(context).pop(false);
    }
  }

  Future<void> _submitOrder() async {
    if (_isSubmitting || _entries.isEmpty) return;
    setState(() => _isSubmitting = true);
    HapticFeedback.heavyImpact();

    final cartList = _entries
        .map((e) => {
              'product_id': e.product.globalProductId ?? e.product.id,
              if (e.product.globalProductId != null)
                'global_product_id': e.product.globalProductId,
              if (e.product.customerProductId != null)
                'customer_product_id': e.product.customerProductId,
              if (e.product.supplierProductId != null)
                'supplier_product_id': e.product.supplierProductId,
              'name': e.product.name,
              'qty': e.qty,
              'price': e.product.price,
            })
        .toList();

    final success = await ApiService.sendOrderMessage(
      companyId: widget.companyId,
      enduserId: widget.enduserId,
      buyerCompanyId: widget.buyerCompanyId,
      cartItems: cartList,
      note: _noteController.text.trim().isNotEmpty
          ? _noteController.text.trim()
          : null,
      senderType: widget.senderType,
    );

    if (!mounted) return;

    if (success) {
      setState(() {
        _isSubmitting = false;
        _stage = _QuickOrderModalStage.sendingSuccess;
      });
    } else {
      setState(() => _isSubmitting = false);
      CustomSnackBar.show(
        context: context,
        message: 'Could not place order. Please try again.',
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom;
    final safeBottom = media.padding.bottom;
    final sheetHeight = _stage == _QuickOrderModalStage.review
        ? (media.size.height * 0.56).clamp(380.0, 520.0)
        : 320.0;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        height: sheetHeight + safeBottom,
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFCFFFFFF), Color(0xF5EDF3FC)],
          ),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
          border: Border.all(color: Colors.white, width: 1.4),
          boxShadow: const [
            BoxShadow(
              color: Color(0x28141E3C),
              blurRadius: 28,
              offset: Offset(0, -6),
            ),
          ],
        ),
        child: Column(
          children: [
            // Drag Handle
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 4),
                width: 42,
                height: 4.5,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 320),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                child: _stage == _QuickOrderModalStage.review
                    ? _buildReviewContent(safeBottom)
                    : _buildSuccessContent(safeBottom),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReviewContent(double safeBottom) {
    return Padding(
      key: const ValueKey('quick-order-review'),
      padding: EdgeInsets.fromLTRB(18, 8, 18, safeBottom + 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Confirm Order',
                      style: CompanyGlassTokens.textStyle(
                        size: 21,
                        weight: FontWeight.w800,
                        letterSpacing: -0.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${widget.storeName} · ${_entries.length} product${_entries.length == 1 ? '' : 's'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: CompanyGlassTokens.textStyle(
                        size: 13,
                        weight: FontWeight.w500,
                        color: CompanyGlassTokens.muted,
                      ),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () => Navigator.of(context).pop(false),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: const BoxDecoration(
                    color: CompanyGlassTokens.softBlue,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: CompanyGlassTokens.muted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Selected products list fills available half-sheet height
          Expanded(
            child: ListView.separated(
              physics: const BouncingScrollPhysics(),
              itemCount: _entries.length,
              separatorBuilder: (context, index) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final entry = _entries[index];
                final unitText = entry.product.unit?.trim() ?? '';
                final catText = entry.product.category.trim();
                final metaText = [
                  if (catText.isNotEmpty) catText,
                  if (unitText.isNotEmpty) unitText,
                ].join(' · ');
                final staggerMs = (index.clamp(0, 4)) * 45;
                return TweenAnimationBuilder<double>(
                  key: ValueKey('confirm-row-${entry.product.id ?? entry.product.name}'),
                  tween: Tween(begin: 0.0, end: 1.0),
                  duration: Duration(milliseconds: 280 + staggerMs),
                  curve: Curves.easeOutCubic,
                  builder: (context, val, child) {
                    return Opacity(
                      opacity: val,
                      child: Transform.translate(
                        offset: Offset(0, 12 * (1 - val)),
                        child: child,
                      ),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x0A141E3C),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F6FD),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: widget.thumbBuilder(entry.product),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.product.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: CompanyGlassTokens.textStyle(
                                size: 14.5,
                                weight: FontWeight.w700,
                              ),
                            ),
                            if (metaText.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                metaText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: CompanyGlassTokens.textStyle(
                                  size: 12,
                                  weight: FontWeight.w500,
                                  color: CompanyGlassTokens.muted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        height: 32,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: CompanyGlassTokens.softBlue,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GestureDetector(
                              onTap: () => _updateEntryQty(index, -1),
                              child: const SizedBox(
                                width: 26,
                                height: 30,
                                child: Icon(
                                  Icons.remove_rounded,
                                  size: 15,
                                  color: CompanyGlassTokens.blue,
                                ),
                              ),
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 6),
                              child: Text(
                                '${entry.qty}',
                                style: CompanyGlassTokens.textStyle(
                                  size: 13,
                                  weight: FontWeight.w800,
                                  color: CompanyGlassTokens.blue,
                                ),
                              ),
                            ),
                            GestureDetector(
                              onTap: () => _updateEntryQty(index, 1),
                              child: const SizedBox(
                                width: 26,
                                height: 30,
                                child: Icon(
                                  Icons.add_rounded,
                                  size: 15,
                                  color: CompanyGlassTokens.blue,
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
            ),
          ),

          const SizedBox(height: 10),

          // Compact Note Input + Total Pill
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white, width: 1),
                  ),
                  child: TextField(
                    controller: _noteController,
                    maxLines: 1,
                    style: CompanyGlassTokens.textStyle(
                      size: 13.5,
                      weight: FontWeight.w600,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Add a note (optional)',
                      hintStyle: CompanyGlassTokens.textStyle(
                        size: 13,
                        color: CompanyGlassTokens.subtle,
                      ),
                      prefixIcon: const Icon(
                        Icons.edit_note_rounded,
                        size: 19,
                        color: CompanyGlassTokens.blue,
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 11,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: CompanyGlassTokens.softBlue,
                  borderRadius: BorderRadius.circular(16),
                ),
                alignment: Alignment.center,
                child: Text(
                  '$_totalItems item${_totalItems == 1 ? '' : 's'}',
                  style: CompanyGlassTokens.textStyle(
                    size: 13.5,
                    weight: FontWeight.w800,
                    color: CompanyGlassTokens.blue,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Bottom Actions
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _isSubmitting
                      ? null
                      : () => Navigator.of(context).pop(false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: CompanyGlassTokens.muted,
                    side: const BorderSide(color: Color(0xFFD0D7E6)),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                    ),
                  ),
                  child: Text(
                    'Cancel',
                    style: CompanyGlassTokens.textStyle(
                      size: 14.5,
                      weight: FontWeight.w700,
                      color: CompanyGlassTokens.muted,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  onPressed: _isSubmitting ? null : _submitOrder,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CompanyGlassTokens.blue,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(22),
                    ),
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Place Order',
                          style: CompanyGlassTokens.textStyle(
                            size: 14.5,
                            weight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessContent(double safeBottom) {
    return Center(
      key: const ValueKey('quick-order-success'),
      child: Padding(
        padding: EdgeInsets.fromLTRB(24, 14, 24, safeBottom + 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _LiquidGlassOrderCheckmark(
              onCompleted: () {
                Future.delayed(const Duration(milliseconds: 650), () {
                  if (mounted) {
                    Navigator.of(context).pop(true);
                  }
                });
              },
            ),
            const SizedBox(height: 20),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.0, end: 1.0),
              duration: const Duration(milliseconds: 520),
              curve: const Interval(0.25, 1.0, curve: Curves.easeOutCubic),
              builder: (context, v, child) {
                return Opacity(
                  opacity: v,
                  child: Transform.translate(
                    offset: Offset(0, 14 * (1 - v)),
                    child: child,
                  ),
                );
              },
              child: Column(
                children: [
                  Text(
                    'Order Placed!',
                    style: CompanyGlassTokens.textStyle(
                      size: 22,
                      weight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Added cleanly to your chat with ${widget.storeName}',
                    textAlign: TextAlign.center,
                    style: CompanyGlassTokens.textStyle(
                      size: 13.5,
                      color: CompanyGlassTokens.muted,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: CompanyGlassTokens.softBlue,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      '$_totalItems item${_totalItems == 1 ? '' : 's'} sent',
                      style: CompanyGlassTokens.textStyle(
                        size: 12.5,
                        weight: FontWeight.w800,
                        color: CompanyGlassTokens.blue,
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
  }
}

class _LiquidGlassOrderCheckmark extends StatefulWidget {
  final VoidCallback onCompleted;

  const _LiquidGlassOrderCheckmark({required this.onCompleted});

  @override
  State<_LiquidGlassOrderCheckmark> createState() =>
      _LiquidGlassOrderCheckmarkState();
}

class _LiquidGlassOrderCheckmarkState extends State<_LiquidGlassOrderCheckmark>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..forward().then((_) {
        if (mounted) widget.onCompleted();
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        final ringScale =
            Curves.easeOutCubic.transform((t / 0.55).clamp(0.0, 1.0));
        final checkProgress =
            Curves.easeOutCubic.transform(((t - 0.35) / 0.45).clamp(0.0, 1.0));
        final pop = t > 0.72
            ? 1.0 +
                0.08 *
                    Curves.elasticOut
                        .transform(((t - 0.72) / 0.28).clamp(0.0, 1.0))
            : 1.0;

        return Transform.scale(
          scale: pop,
          child: SizedBox(
            width: 96,
            height: 96,
            child: CustomPaint(
              painter: _LiquidGlassCheckPainter(
                circleProgress: ringScale,
                checkProgress: checkProgress,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LiquidGlassCheckPainter extends CustomPainter {
  final double circleProgress;
  final double checkProgress;

  _LiquidGlassCheckPainter({
    required this.circleProgress,
    required this.checkProgress,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxR = size.width / 2;

    // Soft concentric Liquid Glass halo rings (subtle, zero neon glow)
    final outerHalo = Paint()
      ..color = CompanyGlassTokens.softBlue.withValues(alpha: 0.75 * circleProgress)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, maxR * circleProgress, outerHalo);

    final innerFill = Paint()
      ..color = CompanyGlassTokens.blue
      ..style = PaintingStyle.fill;
    canvas.drawCircle(center, (maxR - 10) * circleProgress, innerFill);

    if (checkProgress > 0) {
      final checkPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.6
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;

      final p1 = Offset(size.width * 0.32, size.height * 0.51);
      final p2 = Offset(size.width * 0.45, size.height * 0.63);
      final p3 = Offset(size.width * 0.68, size.height * 0.38);

      final path = Path()..moveTo(p1.dx, p1.dy);
      if (checkProgress <= 0.45) {
        final seg = checkProgress / 0.45;
        path.lineTo(
          p1.dx + (p2.dx - p1.dx) * seg,
          p1.dy + (p2.dy - p1.dy) * seg,
        );
      } else {
        final seg = (checkProgress - 0.45) / 0.55;
        path.lineTo(p2.dx, p2.dy);
        path.lineTo(
          p2.dx + (p3.dx - p2.dx) * seg,
          p2.dy + (p3.dy - p2.dy) * seg,
        );
      }
      canvas.drawPath(path, checkPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _LiquidGlassCheckPainter oldDelegate) {
    return oldDelegate.circleProgress != circleProgress ||
        oldDelegate.checkProgress != checkProgress;
  }
}
