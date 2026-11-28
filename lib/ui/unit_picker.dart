import 'package:flutter/material.dart';

import '../i18n.dart';
import '../theme.dart';

/// Units in three friendly groups.
const unitGroups = <(String, String, String, List<String>)>[
  ('🔢', 'Count', 'عدد', ['', 'pcs', 'pack', 'can', 'bottle', 'jar', 'slice', 'clove', 'bunch', 'serving']),
  ('⚖️', 'Weight', 'وزن', ['g', 'kg', 'lb', 'oz']),
  ('🥛', 'Volume', 'حجم', ['ml', 'l', 'cup', 'tbsp', 'tsp', 'pinch']),
];

/// Compact "kg ▾" pill; tap opens the grouped picker.
class UnitPicker extends StatelessWidget {
  const UnitPicker({super.key, required this.unit, required this.onChanged});
  final String unit;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () async {
            final u = await pickUnit(context, unit);
            if (u != null) onChanged(u);
          },
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 10, 14),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(unitLabel(unit), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              const SizedBox(width: 4),
              const Icon(Icons.expand_more_rounded, color: C.muted, size: 20),
            ]),
          ),
        ),
      );
}

Future<String?> pickUnit(BuildContext context, String current) => showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (emoji, en, ar, units) in unitGroups) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 8),
                  child: Text('$emoji  ${tx(en, ar)}',
                      style: const TextStyle(fontWeight: FontWeight.w900, color: C.muted)),
                ),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final u in units)
                    ChoiceChip(
                      label: Text(unitLabel(u)),
                      selected: u == current,
                      showCheckmark: false,
                      selectedColor: C.brown,
                      backgroundColor: Colors.white,
                      side: BorderSide.none,
                      shape: const StadiumBorder(),
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: u == current ? Colors.white : C.cocoa,
                      ),
                      onSelected: (_) => Navigator.pop(ctx, u),
                    ),
                ]),
              ],
            ],
          ),
        ),
      ),
    );
