import 'package:material_ui/material_ui.dart';
import '../widgets/skeleton.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../models/driver_profile.dart';
import '../models/driver_vehicle.dart';
import '../services/api_exception.dart';
import '../services/api_service.dart';
import '../state/profile_provider.dart';
import '../theme.dart';
import '../widgets/fleet/fleet_widgets.dart';
import '../widgets/fmt.dart';

const _docTypes = ['QID', 'Driving License', 'Passport', 'National Identification'];

/// Vehicle type keys the backend accepts (fleet.models.VEHICLE_CHOICES),
/// paired with a human label for the dropdown.
const _vehicleTypes = <(String, String)>[
  ('bike', 'Bike'),
  ('car', 'Car'),
  ('van', 'Van'),
  ('pickup', 'Pickup'),
  ('pickup3ton', 'Pickup 3Ton'),
  ('pickup_big', 'Pickup Big Items'),
];

String _vehicleTypeLabel(String key) =>
    _vehicleTypes.firstWhere((e) => e.$1 == key, orElse: () => (key, key)).$2;

/// Badge for a document's expiry: "Expired" (past) or "Expiring" (within 30
/// days). Returns null when there is no expiry or it is comfortably in future.
({String label, FleetTone tone})? documentExpiryBadge(DateTime? expiry) {
  if (expiry == null) return null;
  final now = DateTime.now();
  if (expiry.isBefore(now)) return (label: 'Expired', tone: FleetTone.danger);
  if (expiry.isBefore(now.add(const Duration(days: 30)))) {
    return (label: 'Expiring', tone: FleetTone.warning);
  }
  return null;
}

/// Vehicles & documents (pushed from Profile). Vehicles are read-only; a form
/// uploads or updates a document (type, number, expiry, optional front/back).
class VehiclesDocumentsScreen extends StatefulWidget {
  const VehiclesDocumentsScreen({super.key});
  @override
  State<VehiclesDocumentsScreen> createState() => _VehiclesDocumentsScreenState();
}

class _VehiclesDocumentsScreenState extends State<VehiclesDocumentsScreen> {
  final _numberCtrl = TextEditingController();
  final _expiryCtrl = TextEditingController();
  String _type = _docTypes.first;
  String? _frontPath;
  String? _backPath;
  bool _submitting = false;
  String? _numberError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final p = context.read<ProfileProvider>();
      if (p.profile == null && !p.isLoading) p.load();
    });
  }

  @override
  void dispose() {
    _numberCtrl.dispose();
    _expiryCtrl.dispose();
    super.dispose();
  }

  Future<void> _pick(bool front) async {
    final from = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              leading: const Icon(Icons.photo_camera),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera)),
          ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
        ]),
      ),
    );
    if (from == null) return;
    final XFile? x;
    try {
      x = await ImagePicker().pickImage(source: from, imageQuality: 70, maxWidth: 2000);
    } catch (_) {
      // pickImage throws (PlatformException) on denied camera/gallery permission
      // or a picker already open; tell the driver instead of failing silently.
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the camera or gallery.')));
      return;
    }
    if (x == null || !mounted) return;
    setState(() => front ? _frontPath = x!.path : _backPath = x!.path);
  }

  Future<void> _pickExpiry() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      helpText: 'Expiry date on the document',
      initialDate: DateTime.tryParse(_expiryCtrl.text) ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 20),
    );
    if (d == null || !mounted) return;
    setState(() => _expiryCtrl.text =
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}');
  }

  Future<void> _submit() async {
    final number = _numberCtrl.text.trim();
    if (number.isEmpty) {
      setState(() => _numberError = 'Enter the number on the document');
      return;
    }
    setState(() => _submitting = true);
    final api = context.read<ApiService>();
    final profile = context.read<ProfileProvider>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final action = await api.uploadDocument(
        documentType: _type,
        documentNo: number,
        expiry: _expiryCtrl.text.trim().isEmpty ? null : _expiryCtrl.text.trim(),
        frontPath: _frontPath,
        backPath: _backPath,
      );
      await profile.load();
      if (!mounted) return;
      _numberCtrl.clear();
      _expiryCtrl.clear();
      setState(() {
        _frontPath = null;
        _backPath = null;
      });
      messenger.showSnackBar(SnackBar(content: Text('Document $action — pending review')));
    } catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text(e is ApiException ? e.userMessage : 'Could not upload the document. Please try again.')));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<ProfileProvider>();
    final d = p.profile;
    return Scaffold(
      appBar: AppBar(title: const Text('Vehicles & Documents')),
      body: d == null
          ? (p.error != null
              ? FleetEmpty(
                  icon: Icons.cloud_off,
                  title: 'Could not load',
                  text: p.error,
                  action: FilledButton(onPressed: p.load, child: const Text('Retry')),
                )
              : const SkeletonPage())
          : RefreshIndicator(
              onRefresh: p.load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _vehicles(d, canEdit: p.canEditProfile),
                  const SizedBox(height: 16),
                  _documents(d),
                  const SizedBox(height: 16),
                  _uploadForm(),
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }

  Widget _vehicles(DriverProfile d, {required bool canEdit}) => FleetCard(
        title: 'Vehicles',
        icon: Icons.directions_car,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (d.vehicles.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('No vehicles on file.', style: TextStyle(color: context.ez.textMuted)))
            else
              for (final v in d.vehicles)
                FleetListItem(
                  icon: Icons.two_wheeler,
                  title: v.vehicleType.isEmpty ? 'Vehicle' : _vehicleTypeLabel(v.vehicleType),
                  subtitle: [v.vehicleNo, v.vehicleModel, v.vehicleColor]
                      .whereType<String>()
                      .where((e) => e.isNotEmpty)
                      .join(' · '),
                  onTap: canEdit ? () => _openVehicleSheet(existing: v) : null,
                  trailing: FleetBadge(
                    v.vehicleStatus.isEmpty ? '—' : v.vehicleStatus,
                    tone: v.vehicleStatus == 'active' ? FleetTone.success : FleetTone.neutral,
                  ),
                ),
            const SizedBox(height: 12),
            if (canEdit)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _submitting ? null : () => _openVehicleSheet(),
                  icon: const Icon(Icons.add),
                  label: const Text('Add vehicle'),
                ),
              )
            else
              Text('Contact the office to change this.',
                  style: TextStyle(color: context.ez.textMuted, fontSize: 13)),
          ],
        ),
      );

  Future<void> _openVehicleSheet({DriverVehicle? existing}) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _VehicleSheet(
        existing: existing,
        onSubmit: (type, no, model, color, status) =>
            _saveVehicle(existing, type, no, model, color, status),
      ),
    );
  }

  /// Null when saved, else why not (shown in the form, which stays open).
  Future<String?> _saveVehicle(DriverVehicle? existing, String type, String? no,
      String? model, String? color, String status) async {
    final api = context.read<ApiService>();
    final profile = context.read<ProfileProvider>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (existing == null) {
        await api.addVehicle(
          vehicleType: type,
          vehicleNo: no,
          vehicleModel: model,
          vehicleColor: color,
          vehicleStatus: status,
        );
      } else {
        await api.updateVehicle(
          existing.id,
          vehicleType: type,
          vehicleNo: no,
          vehicleModel: model,
          vehicleColor: color,
          vehicleStatus: status,
        );
      }
      await profile.load();
      messenger.showSnackBar(SnackBar(
          content: Text(existing == null ? 'Vehicle added' : 'Vehicle updated')));
      return null;
    } catch (e) {
      return e is ApiException ? e.userMessage : 'Could not save the vehicle. Please try again.';
    }
  }

  Widget _documents(DriverProfile d) => FleetCard(
        title: 'Documents',
        icon: Icons.description,
        child: d.documents.isEmpty
            ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('No documents on file.', style: TextStyle(color: context.ez.textMuted)))
            : Column(children: [
                for (final doc in d.documents)
                  FleetListItem(
                    icon: Icons.badge,
                    title: doc.documentType ?? 'Document',
                    subtitle: [
                      if (doc.documentNo.isNotEmpty) '#${doc.documentNo}',
                      if (doc.expiryDate != null) 'exp ${shortDate(doc.expiryDate)}',
                    ].join(' · '),
                    trailing: switch (documentExpiryBadge(doc.expiryDate)) {
                      final b? => FleetBadge(b.label, tone: b.tone),
                      null => null,
                    },
                  ),
              ]),
      );

  Widget _uploadForm() => FleetCard(
        title: 'Upload / update a document',
        icon: Icons.upload_file,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'Type'),
              items: [for (final t in _docTypes) DropdownMenuItem(value: t, child: Text(t))],
              onChanged: (v) => setState(() => _type = v ?? _type),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('doc_number'),
              controller: _numberCtrl,
              onChanged: (_) {
                if (_numberError != null) setState(() => _numberError = null);
              },
              decoration: InputDecoration(labelText: 'Document number', errorText: _numberError),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('doc_expiry'),
              controller: _expiryCtrl,
              readOnly: true,
              onTap: _pickExpiry,
              decoration: const InputDecoration(
                  labelText: 'Expiry date (optional)', suffixIcon: Icon(Icons.calendar_month)),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pick(true),
                  icon: const Icon(Icons.photo_camera_back),
                  label: Text(_frontPath == null ? 'Front image' : 'Front ✓'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _pick(false),
                  icon: const Icon(Icons.photo_camera_back),
                  label: Text(_backPath == null ? 'Back image' : 'Back ✓'),
                ),
              ),
            ]),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _submitting ? null : _submit,
                icon: _submitting
                    ? const SizedBox(
                        width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.cloud_upload),
                label: const Text('Upload document'),
              ),
            ),
          ],
        ),
      );
}

/// Bottom-sheet form to add or edit one vehicle. Reports the entered values to
/// [onSubmit] (which performs the API call + reload) and then closes itself.
class _VehicleSheet extends StatefulWidget {
  const _VehicleSheet({required this.onSubmit, this.existing});
  final DriverVehicle? existing;
  final Future<String?> Function(
      String type, String? no, String? model, String? color, String status) onSubmit;

  @override
  State<_VehicleSheet> createState() => _VehicleSheetState();
}

class _VehicleSheetState extends State<_VehicleSheet> {
  late String _type;
  late String _status;
  late final TextEditingController _noCtrl;
  late final TextEditingController _modelCtrl;
  late final TextEditingController _colorCtrl;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _type = (e != null && _vehicleTypes.any((t) => t.$1 == e.vehicleType))
        ? e.vehicleType
        : _vehicleTypes.first.$1;
    _status = e?.vehicleStatus == 'inactive' ? 'inactive' : 'active';
    _noCtrl = TextEditingController(text: e?.vehicleNo ?? '');
    _modelCtrl = TextEditingController(text: e?.vehicleModel ?? '');
    _colorCtrl = TextEditingController(text: e?.vehicleColor ?? '');
  }

  @override
  void dispose() {
    _noCtrl.dispose();
    _modelCtrl.dispose();
    _colorCtrl.dispose();
    super.dispose();
  }

  String? _trimOrNull(TextEditingController c) {
    final v = c.text.trim();
    return v.isEmpty ? null : v;
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    final error = await widget.onSubmit(
      _type,
      _trimOrNull(_noCtrl),
      _trimOrNull(_modelCtrl),
      _trimOrNull(_colorCtrl),
      _status,
    );
    if (!mounted) return;
    if (error == null) return navigator.pop();
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(editing ? 'Edit vehicle' : 'Add vehicle',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _type,
              decoration: const InputDecoration(labelText: 'Type'),
              items: [
                for (final t in _vehicleTypes) DropdownMenuItem(value: t.$1, child: Text(t.$2)),
              ],
              onChanged: (v) => setState(() => _type = v ?? _type),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('vehicle_no'),
              controller: _noCtrl,
              decoration: const InputDecoration(labelText: 'Plate number (optional)'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('vehicle_model'),
              controller: _modelCtrl,
              decoration: const InputDecoration(labelText: 'Model (optional)'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('vehicle_color'),
              controller: _colorCtrl,
              decoration: const InputDecoration(labelText: 'Color (optional)'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _status,
              decoration: const InputDecoration(labelText: 'Status'),
              items: const [
                DropdownMenuItem(value: 'active', child: Text('Active')),
                DropdownMenuItem(value: 'inactive', child: Text('Inactive')),
              ],
              onChanged: (v) => setState(() => _status = v ?? _status),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: EzzyColors.danger)),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _busy ? null : _save,
                icon: _busy
                    ? const SizedBox(
                        width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.save),
                label: const Text('Save vehicle'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
