import 'package:flutter/material.dart';
import '../widgets/skeleton.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../models/driver_profile.dart';
import '../services/api_service.dart';
import '../state/profile_provider.dart';
import '../theme.dart';
import '../widgets/fleet/fleet_widgets.dart';
import '../widgets/fmt.dart';

const _docTypes = ['QID', 'Driving License', 'Passport', 'National Identification'];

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
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 70);
    if (x == null) return;
    setState(() => front ? _frontPath = x.path : _backPath = x.path);
  }

  Future<void> _submit() async {
    final number = _numberCtrl.text.trim();
    if (number.isEmpty) return;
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
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not upload the document.')));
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
                  _vehicles(d),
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

  Widget _vehicles(DriverProfile d) => FleetCard(
        title: 'Vehicles',
        icon: Icons.directions_car,
        child: d.vehicles.isEmpty
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('No vehicles on file.', style: TextStyle(color: EzzyColors.grey500)))
            : Column(children: [
                for (final v in d.vehicles)
                  FleetListItem(
                    icon: Icons.two_wheeler,
                    title: v.vehicleType.isEmpty ? 'Vehicle' : v.vehicleType,
                    subtitle: [v.vehicleNo, v.vehicleModel, v.vehicleColor]
                        .whereType<String>()
                        .where((e) => e.isNotEmpty)
                        .join(' · '),
                    trailing: FleetBadge(
                      v.vehicleStatus.isEmpty ? '—' : v.vehicleStatus,
                      tone: v.vehicleStatus == 'active' ? FleetTone.success : FleetTone.neutral,
                    ),
                  ),
              ]),
      );

  Widget _documents(DriverProfile d) => FleetCard(
        title: 'Documents',
        icon: Icons.description,
        child: d.documents.isEmpty
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('No documents on file.', style: TextStyle(color: EzzyColors.grey500)))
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
              decoration: const InputDecoration(labelText: 'Document number'),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('doc_expiry'),
              controller: _expiryCtrl,
              decoration: const InputDecoration(labelText: 'Expiry (YYYY-MM-DD, optional)'),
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
