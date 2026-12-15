import 'package:flutter/material.dart';

class SearchablePicker extends StatefulWidget {
  final String title;
  final String? selectedValue;
  final List<String> items;
  final String hintText;
  final ValueChanged<String> onChanged;
  final String Function(String)? displayTransformer;

  const SearchablePicker({
    super.key,
    required this.title,
    required this.selectedValue,
    required this.items,
    required this.hintText,
    required this.onChanged,
    this.displayTransformer,
  });

  @override
  State<SearchablePicker> createState() => _SearchablePickerState();
}

class _SearchablePickerState extends State<SearchablePicker> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  bool _showSuggestions = false;

  @override
  void initState() {
    super.initState();
    _controller.text = widget.selectedValue != null
        ? (widget.displayTransformer != null
            ? widget.displayTransformer!(widget.selectedValue!)
            : widget.selectedValue!)
        : '';
    _focusNode.addListener(_onFocusChange);
  }

  @override
  void didUpdateWidget(covariant SearchablePicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedValue != oldWidget.selectedValue) {
      final newText = widget.selectedValue != null
          ? (widget.displayTransformer != null
              ? widget.displayTransformer!(widget.selectedValue!)
              : widget.selectedValue!)
          : '';
      if (_controller.text != newText) {
        _controller.text = newText;
      }
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (_focusNode.hasFocus) {
      setState(() {
        _showSuggestions = true;
      });
    } else {
      // Revert search query to the actual selected value if focus is lost without choosing
      _controller.text = widget.selectedValue != null
          ? (widget.displayTransformer != null
              ? widget.displayTransformer!(widget.selectedValue!)
              : widget.selectedValue!)
          : '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _controller.text.trim().toLowerCase();
    final filteredItems = widget.items.where((item) {
      final displayName = widget.displayTransformer != null
          ? widget.displayTransformer!(item)
          : item;
      return displayName.toLowerCase().contains(query) ||
          item.toLowerCase().contains(query);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(16),
          ),
          child: TextField(
            controller: _controller,
            focusNode: _focusNode,
            onChanged: (val) {
              setState(() {
                // Trigger rebuild to update suggestion list filters
              });
            },
            style: const TextStyle(
              color: Colors.black87,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
            decoration: InputDecoration(
              labelText: widget.hintText,
              labelStyle: TextStyle(
                color: Colors.black.withValues(alpha: 0.6),
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
              floatingLabelStyle: const TextStyle(
                color: Color(0xFF0EA5E9),
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
              suffixIcon: _controller.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded, color: Color(0xFF94A3B8)),
                      onPressed: () {
                        _controller.clear();
                        widget.onChanged('');
                        setState(() {});
                      },
                    )
                  : IconButton(
                      icon: Icon(
                        _showSuggestions
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        color: const Color(0xFF0EA5E9),
                      ),
                      onPressed: () {
                        setState(() {
                          if (_showSuggestions) {
                            _showSuggestions = false;
                            _focusNode.unfocus();
                          } else {
                            _showSuggestions = true;
                            _focusNode.requestFocus();
                          }
                        });
                      },
                    ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(
                  color: Color(0xFFCBD5E1),
                  width: 1.5,
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(
                  color: Color(0xFFCBD5E1),
                  width: 1.5,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(
                  color: Color(0xFF0EA5E9),
                  width: 1.5,
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            ),
          ),
        ),
        if (_showSuggestions && filteredItems.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            constraints: const BoxConstraints(maxHeight: 180),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFCBD5E1), width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: ListView.builder(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: filteredItems.length,
                itemBuilder: (context, index) {
                  final item = filteredItems[index];
                  final displayLabel = widget.displayTransformer != null
                      ? widget.displayTransformer!(item)
                      : item;
                  final isSelected = item == widget.selectedValue;

                  return Container(
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: index == filteredItems.length - 1
                            ? BorderSide.none
                            : const BorderSide(color: Color(0xFFF1F5F9)),
                      ),
                    ),
                    child: ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      title: Text(
                        displayLabel,
                        style: TextStyle(
                          color: isSelected
                              ? const Color(0xFF0EA5E9)
                              : const Color(0xFF1E293B),
                          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                      trailing: isSelected
                          ? const Icon(
                              Icons.check_circle_rounded,
                              color: Color(0xFF0EA5E9),
                              size: 18,
                            )
                          : null,
                      onTap: () {
                        _controller.text = displayLabel;
                        widget.onChanged(item);
                        setState(() {
                          _showSuggestions = false;
                        });
                        _focusNode.unfocus();
                      },
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ],
    );
  }
}
