import 'package:flutter/material.dart';
import '../design_system/bota_icons.dart';

/// The most customers a business can set (the server allows 1–50).
const int maxChairs = 50;

/// How many customers a business serves at the same time: chairs, bays,
/// staff. Each one can be booked for the same time slot.
class ChairCountField extends StatelessWidget {
  const ChairCountField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Row(
      children: <Widget>[
        Expanded(
          child: Text(
            'How many customers can you serve at the same time? '
            'For example, the number of chairs.',
            style: text.bodySmall,
          ),
        ),
        IconButton(
          tooltip: 'One fewer',
          icon: const Icon(BotaIcons.minusCircleFill),
          onPressed: value > 1 ? () => onChanged(value - 1) : null,
        ),
        SizedBox(
          width: 32,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: text.titleMedium,
          ),
        ),
        IconButton(
          tooltip: 'One more',
          icon: const Icon(BotaIcons.plusCircleFill),
          onPressed: value < maxChairs ? () => onChanged(value + 1) : null,
        ),
      ],
    );
  }
}
