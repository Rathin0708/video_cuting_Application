import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// HH:MM:SS entry for the "split every" duration. Reports a complete
/// [Duration] to [onChanged] on every keystroke; callers decide what a
/// zero duration means (SplitConfigScreen disables Continue on it).
class DurationInput extends StatefulWidget {
  const DurationInput({super.key, required this.initialValue, required this.onChanged});

  final Duration initialValue;
  final ValueChanged<Duration> onChanged;

  @override
  State<DurationInput> createState() => _DurationInputState();
}

class _DurationInputState extends State<DurationInput> {
  late final TextEditingController _hours;
  late final TextEditingController _minutes;
  late final TextEditingController _seconds;

  @override
  void initState() {
    super.initState();
    _hours = TextEditingController(text: '${widget.initialValue.inHours}');
    _minutes = TextEditingController(text: '${widget.initialValue.inMinutes.remainder(60)}');
    _seconds = TextEditingController(text: '${widget.initialValue.inSeconds.remainder(60)}');
  }

  @override
  void dispose() {
    _hours.dispose();
    _minutes.dispose();
    _seconds.dispose();
    super.dispose();
  }

  void _emit() {
    final h = int.tryParse(_hours.text) ?? 0;
    final m = int.tryParse(_minutes.text) ?? 0;
    final s = int.tryParse(_seconds.text) ?? 0;
    widget.onChanged(Duration(hours: h, minutes: m, seconds: s));
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _field(_hours, 'HH'),
        const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Text(':')),
        _field(_minutes, 'MM'),
        const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Text(':')),
        _field(_seconds, 'SS'),
      ],
    );
  }

  Widget _field(TextEditingController controller, String label) {
    return SizedBox(
      width: 64,
      child: TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        textAlign: TextAlign.center,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        onChanged: (_) => _emit(),
      ),
    );
  }
}
