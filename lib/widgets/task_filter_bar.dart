import 'package:material_ui/material_ui.dart';

import '../models/task_filter.dart';
import '../theme.dart';

/// The PWA's filter row: area, zone, status, sort and a search box.
class TaskFilterBar extends StatefulWidget {
  const TaskFilterBar({
    super.key,
    required this.filter,
    required this.zones,
    required this.onChanged,
    this.statuses = const {},
  });
  final TaskFilter filter;
  final List<String> zones;
  final Map<String, String> statuses;
  final ValueChanged<TaskFilter> onChanged;

  @override
  State<TaskFilterBar> createState() => _TaskFilterBarState();
}

class _TaskFilterBarState extends State<TaskFilterBar> {
  late final _text = TextEditingController(text: widget.filter.query);
  late bool _searching = widget.filter.query.isNotEmpty;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _emit({String? query, String? area, String? sort, String? Function()? zone, String? Function()? status}) {
    final f = widget.filter;
    widget.onChanged(TaskFilter(
      query: query ?? f.query,
      area: area ?? f.area,
      sort: sort ?? f.sort,
      zone: zone == null ? f.zone : zone(),
      status: status == null ? f.status : status(),
    ));
  }

  void _toggleSearch() {
    setState(() => _searching = !_searching);
    if (!_searching) {
      _text.clear();
      _emit(query: '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.filter;
    const areas = {'all': 'All Areas', 'doha': 'Doha', 'qatar': 'Qatar'};
    const sorts = {'code': 'By Task #', 'date': 'By Date', 'zone': 'By Zone', 'status': 'By Status'};
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Column(children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            IconButton.outlined(
              tooltip: 'Search name, mobile or task #',
              visualDensity: VisualDensity.compact,
              icon: Icon(_searching ? Icons.close : Icons.search, size: 20),
              onPressed: _toggleSearch,
            ),
            const SizedBox(width: 6),
            _Menu(value: f.area, options: areas, active: f.area != 'all', onPick: (v) => _emit(area: v)),
            _Menu(
              value: f.zone ?? '',
              options: {'': 'All Zones', for (final z in widget.zones) z: 'Zone $z'},
              active: f.zone != null,
              onPick: (v) => _emit(zone: () => v.isEmpty ? null : v),
            ),
            if (widget.statuses.isNotEmpty)
              _Menu(
                value: f.status ?? '',
                options: {'': 'All Status', ...widget.statuses},
                active: f.status != null,
                onPick: (v) => _emit(status: () => v.isEmpty ? null : v),
              ),
            _Menu(value: f.sort, options: sorts, active: false, onPick: (v) => _emit(sort: v)),
          ]),
        ),
        if (_searching) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _text,
            autofocus: true,
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
                hintText: 'Search name, mobile or task #', prefixIcon: Icon(Icons.search), isDense: true),
            onChanged: (v) => _emit(query: v),
          ),
        ],
      ]),
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu({required this.value, required this.options, required this.active, required this.onPick});
  final String value;
  final Map<String, String> options;
  final bool active;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final ez = context.ez;
    final fg = active ? Colors.white : ez.textStrong;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: PopupMenuButton<String>(
        initialValue: value,
        onSelected: onPick,
        itemBuilder: (_) => [
          for (final o in options.entries) PopupMenuItem(value: o.key, child: Text(o.value)),
        ],
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
          decoration: BoxDecoration(
            color: active ? EzzyColors.navy : ez.surface,
            borderRadius: BorderRadius.circular(EzzyColors.radiusSm),
            border: Border.all(color: active ? EzzyColors.navy : ez.surfaceBorder),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(options[value] ?? 'Zone $value',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: fg)),
            Icon(Icons.arrow_drop_down, size: 18, color: fg),
          ]),
        ),
      ),
    );
  }
}
