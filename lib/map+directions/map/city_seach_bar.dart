// ignore: file_names
import 'package:flutter/material.dart';
import 'package:routeappyeni/globals.dart';
import 'package:routeappyeni/mainpage.dart' show cityDisplayName;
import 'package:routeappyeni/map+directions/cityNameToIdModel.dart';

// ─── Design Tokens ────────────────────────────────────────────────────────────

const _teal = Color(0xFF2BAE9A);
const _tealLight = Color(0xFF3EC9B4);
const _tealPale = Color(0xFFEAF7F5);
const _tealMid = Color(0xFFC2EDE7);
const _bgColor = Color(0xFFF4F6F8);
const _border = Color(0xFFEDEBE6);
const _textPrimary = Color(0xFF1C1C1C);
const _textMuted = Color(0xFF9B9B9B);

// ─────────────────────────────────────────────────────────────────────────────

class CitySearchBar extends StatefulWidget {
  // cityName: map.dart'ta cityNameToCoords[cityName] ile kamera hareketi yapılır
  final Function(int selectedCityId, String cityName) onCitySelected;

  /// Verilirse kutu haritanın üstünde açılmış arama gibi davranır: klavye
  /// kendiliğinden açılır ve sağda kapatma tuşu görünür.
  final VoidCallback? onClose;

  const CitySearchBar({super.key, required this.onCitySelected, this.onClose});

  @override
  State<CitySearchBar> createState() => _CitySearchBarState();
}

class _CitySearchBarState extends State<CitySearchBar> {
  String? _searchError;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Autocomplete<String>(
      optionsBuilder: (TextEditingValue textEditingValue) {
        if (textEditingValue.text.isEmpty) {
          return const Iterable<String>.empty();
        }
        return cityNameToId.keys.where((String option) {
          return option
              .toLowerCase()
              .contains(textEditingValue.text.toLowerCase());
        });
      },
      onSelected: (String selection) {
        final selected = selection.toLowerCase();
        if (cityNameToId.containsKey(selected)) {
          setState(() {
            _searchError = null;
            globalCityId = cityNameToId[selected]!;
          });
          // cityName'i de geçiyoruz — map.dart kamera hareketi için kullanır
          widget.onCitySelected(cityNameToId[selected]!, selected);
        } else {
          setState(() {
            _searchError = 'Öyle bir şehir yok';
          });
        }
      },
      fieldViewBuilder: (context, controller, focusNode, onEditingComplete) {
        return AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: focusNode.hasFocus ? _tealMid : const Color(0xFFE6E9ED),
            ),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x1F000000),
                  blurRadius: 8,
                  offset: Offset(0, 2)),
            ],
          ),
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            autofocus: widget.onClose != null,
            textInputAction: TextInputAction.search,
            onEditingComplete: onEditingComplete,
            style: const TextStyle(
              fontSize: 14,
              color: _textPrimary,
              fontWeight: FontWeight.w500,
            ),
            decoration: InputDecoration(
              hintText: 'Şehir ara',
              isDense: true,
              suffixIcon: widget.onClose == null
                  ? null
                  : IconButton(
                      tooltip: 'Kapat',
                      onPressed: widget.onClose,
                      icon: const Icon(Icons.close_rounded,
                          size: 19, color: _textMuted),
                    ),
              hintStyle: const TextStyle(color: _textMuted, fontSize: 14),
              prefixIcon: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Icon(
                  Icons.search_rounded,
                  color: focusNode.hasFocus ? _teal : _textMuted,
                  size: 20,
                ),
              ),
              prefixIconConstraints: const BoxConstraints(
                minWidth: 40,
                minHeight: 40,
              ),
              errorText: _searchError,
              errorStyle:
                  const TextStyle(fontSize: 11, color: Color(0xFFE53935)),
              border: InputBorder.none,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 4, vertical: 11),
            ),
          ),
        );
      },
      optionsViewBuilder: (context, onSelected, options) {
        return Align(
          alignment: Alignment.topLeft,
          child: Material(
            color: Colors.transparent,
            elevation: 0,
            child: Container(
              margin: const EdgeInsets.only(top: 6),
              // Liste ekrandan taşmasın: kutuyla aynı genişlik.
              width: MediaQuery.of(context).size.width - 32,
              constraints: const BoxConstraints(maxHeight: 240),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.08),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  shrinkWrap: true,
                  physics: const ClampingScrollPhysics(),
                  itemCount: options.length,
                  itemBuilder: (context, index) {
                    final option = options.elementAt(index);
                    final label = cityDisplayName(cityNameToId[option]) ??
                        option[0].toUpperCase() + option.substring(1);
                    final isLast = index == options.length - 1;

                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        InkWell(
                          onTap: () => onSelected(option),
                          splashColor: _tealPale,
                          highlightColor: _tealPale.withOpacity(0.5),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                            child: Row(
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: _tealPale,
                                    borderRadius: BorderRadius.circular(9),
                                    border:
                                        Border.all(color: _tealMid, width: 1),
                                  ),
                                  child: const Icon(
                                    Icons.location_city_rounded,
                                    color: _teal,
                                    size: 15,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    label,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: _textPrimary,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.arrow_forward_ios_rounded,
                                  size: 12,
                                  color: _textMuted,
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (!isLast)
                          const Divider(height: 1, indent: 58, color: _border),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
