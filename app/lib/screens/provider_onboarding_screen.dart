import '../services/photo_picker.dart';
import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/provider_api.dart';
import 'provider_root_shell.dart';
import '../widgets/app_page_route.dart';

// -----------------------------------------------------------------------------
// ONBOARDING DATA (local UI state)
// -----------------------------------------------------------------------------
class ServiceItem {
  String id;
  String name;
  int durationMinutes;
  double priceETB;

  ServiceItem({
    required this.id,
    required this.name,
    required this.durationMinutes,
    required this.priceETB,
  });
}

class ProviderOnboardingData {
  // Step 1
  String businessName = '';
  String category = 'barber';
  String phoneNumber = '';
  String description = '';
  String location = 'Bole, Addis Ababa';

  // Step 2: an optional cover photo, uploaded once the business exists.
  PickedPhoto? coverPhoto;

  // Step 3
  List<ServiceItem> services = [];

  // Step 4
  List<String> workingDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  TimeOfDay openingTime = const TimeOfDay(hour: 8, minute: 30);
  TimeOfDay closingTime = const TimeOfDay(hour: 19, minute: 0);
  bool enableLunchBreak = true;
  TimeOfDay breakStart = const TimeOfDay(hour: 13, minute: 0);
  TimeOfDay breakEnd = const TimeOfDay(hour: 14, minute: 0);
  List<String> daysOff = ['Sun'];
}

// -----------------------------------------------------------------------------
// PROVIDER ONBOARDING SCREEN
// -----------------------------------------------------------------------------
class ProviderOnboardingScreen extends StatefulWidget {
  final VoidCallback? onSetupComplete;

  const ProviderOnboardingScreen({super.key, this.onSetupComplete});

  @override
  State<ProviderOnboardingScreen> createState() =>
      _ProviderOnboardingScreenState();
}

class _ProviderOnboardingScreenState extends State<ProviderOnboardingScreen> {
  int _currentStep = 0;
  final int _totalSteps = 5;
  final ProviderOnboardingData _data = ProviderOnboardingData();
  final _infoFormKey = GlobalKey<FormState>();
  bool _publishing = false;

  // ── Navigation ────────────────────────────────────────────────────────────
  void _nextStep() {
    if (_currentStep == 0) {
      if (!_infoFormKey.currentState!.validate()) return;
      _infoFormKey.currentState!.save();
    }
    if (_currentStep < _totalSteps - 1) {
      setState(() => _currentStep++);
    }
  }

  void _prevStep() {
    if (_currentStep > 0) setState(() => _currentStep--);
  }

  void _goToStep(int i) => setState(() => _currentStep = i);

  // ── Publish ───────────────────────────────────────────────────────────────
  Future<void> _publishBusiness() async {
    debugPrint('🔵 [publish] tapped. step=$_currentStep');

    // Never call `_infoFormKey.currentState` here. By step 5 the Step 1 Form
    // is unmounted, so `currentState` is null. All data was already saved
    // into `_data` when the user left step 0.

    if (_data.businessName.trim().isEmpty) {
      debugPrint('❌ [publish] business name empty');
      setState(() => _currentStep = 0);
      _snack('Please enter a business name.');
      return;
    }

    if (_data.phoneNumber.trim().isEmpty) {
      debugPrint('❌ [publish] phone number empty');
      setState(() => _currentStep = 0);
      _snack('Please enter a phone number.');
      return;
    }

    final e164 = AuthService.normalizeEthiopianPhone(_data.phoneNumber);
    debugPrint('📞 [publish] normalized phone: $e164');
    if (e164 == null) {
      debugPrint('❌ [publish] phone normalization failed');
      setState(() => _currentStep = 0);
      _snack('Enter a valid Ethiopian phone number.');
      return;
    }

    debugPrint('📋 [publish] services count: ${_data.services.length}');
    if (_data.services.isEmpty) {
      setState(() => _currentStep = 2);
      _snack('Add at least one service before publishing.');
      return;
    }

    setState(() => _publishing = true);

    try {
      debugPrint('🚀 [publish] calling ProviderApi.createBusiness…');
      final profile = await ProviderApi.instance.createBusiness(
        businessName: _data.businessName.trim(),
        categoryId: _data.category,
        phone: e164,
        location: _data.location,
        description: _data.description.trim().isEmpty
            ? null
            : _data.description.trim(),
        openTime: _data.openingTime.hour,
        closeTime: _data.closingTime.hour,
        services: [
          for (final s in _data.services)
            {
              'name': s.name,
              'durationMins': s.durationMinutes,
              'priceETB': s.priceETB,
            },
        ],
        workingHours: _buildWorkingHoursPayload(),
      );
      debugPrint('✅ [publish] created business id=${profile.id}');

      final cover = _data.coverPhoto;
      if (cover != null) {
        try {
          await ProviderApi.instance.setCover(cover.bytes, cover.filename);
        } on ApiException {
          // The business exists; the photo can be added from Business → Photos.
          _snack('Business created. Add the cover photo again from Photos.');
        }
      }

      if (!mounted) return;
      setState(() => _publishing = false);
      _goToProviderShell();
    } on ApiException catch (e) {
      debugPrint(
        '❌ [publish] ApiException ${e.statusCode} ${e.code}: ${e.message}',
      );

      // The backend returns per-field failures under `details` for
      // VALIDATION_ERROR, but the top-level message is always the generic
      // "Validation failed". Print every field so the real cause is visible.
      final details = e.details;
      if (details != null && details.isNotEmpty) {
        debugPrint('📋 [publish] validation details:');
        for (final entry in details.entries) {
          debugPrint('${entry.key}: ${entry.value}');
        }
      }

      if (!mounted) return;
      setState(() => _publishing = false);

      // Already has a business — send them to the shell instead of an error.
      if (e.code == 'BUSINESS_EXISTS') {
        Navigator.of(context).pushAndRemoveUntil(
          AppPageRoute<void>(builder: (_) => const ProviderRootShell()),
          (Route<dynamic> route) => false,
        );
        return;
      }

      if (details != null && details.isNotEmpty) {
        final fieldMessages = details.entries
            .map((entry) {
              final value = entry.value;
              final text = value is List ? value.join('; ') : '$value';
              return '${entry.key}: $text';
            })
            .join('\n');
        _snack('${e.message}\n$fieldMessages');
      } else {
        _snack(e.message);
      }
    } catch (e) {
      debugPrint('❌ [publish] unexpected error: $e');
      if (!mounted) return;
      setState(() => _publishing = false);
      _snack('Something went wrong: $e');
    }
  }

  List<Map<String, dynamic>> _buildWorkingHoursPayload() {
    const weekdayIndex = {
      'Mon': 1,
      'Tue': 2,
      'Wed': 3,
      'Thu': 4,
      'Fri': 5,
      'Sat': 6,
      'Sun': 0,
    };

    String fmt(TimeOfDay t) =>
        '${t.hour.toString().padLeft(2, '0')}:'
        '${t.minute.toString().padLeft(2, '0')}';

    return [
      for (final day in _data.workingDays)
        {
          'dayOfWeek': weekdayIndex[day] ?? 1,
          'openTime': fmt(_data.openingTime),
          'closeTime': fmt(_data.closingTime),
          if (_data.enableLunchBreak) ...{
            'breakStart': fmt(_data.breakStart),
            'breakEnd': fmt(_data.breakEnd),
          },
        },
    ];
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _goToProviderShell() {
    if (widget.onSetupComplete != null) {
      widget.onSetupComplete!();
      return;
    }
    Navigator.of(context).pushAndRemoveUntil(
      AppPageRoute<void>(builder: (_) => const ProviderRootShell()),
      (Route<dynamic> route) => false,
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: _currentStep > 0
            ? IconButton(
                tooltip: 'Back',
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: AppColors.textPrimary,
                ),
                onPressed: _publishing ? null : _prevStep,
              )
            : IconButton(
                tooltip: 'Close',
                icon: const Icon(
                  Icons.close_rounded,
                  color: AppColors.textPrimary,
                ),
                onPressed: _publishing ? null : () => Navigator.pop(context),
              ),
        title: Text(
          'Step ${_currentStep + 1} of $_totalSteps',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: AppColors.textSecondary,
          ),
        ),
        centerTitle: true,
      ),
      body: Column(
        children: [
          _buildProgressHeader(),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: _buildCurrentStepContent(),
            ),
          ),
          _buildBottomNavigationBar(),
        ],
      ),
    );
  }

  Widget _buildProgressHeader() {
    return Container(
      color: AppColors.surface,
      padding: const EdgeInsets.only(left: 20, right: 20, bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: List.generate(_totalSteps, (index) {
              final passed = index <= _currentStep;
              return Expanded(
                child: Container(
                  height: 4,
                  margin: EdgeInsets.only(
                    right: index == _totalSteps - 1 ? 0 : 6,
                  ),
                  decoration: BoxDecoration(
                    color: passed ? AppColors.primary : AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 12),
          Text(
            _getStepTitle(_currentStep),
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  String _getStepTitle(int step) {
    switch (step) {
      case 0:
        return 'Business Information';
      case 1:
        return 'Business Photos';
      case 2:
        return 'Services & Pricing';
      case 3:
        return 'Working Hours';
      case 4:
        return 'Finish Setup';
      default:
        return '';
    }
  }

  Widget _buildCurrentStepContent() {
    switch (_currentStep) {
      case 0:
        return _buildStep1Info();
      case 1:
        return _buildStep2Photos();
      case 2:
        return _buildStep3Services();
      case 3:
        return _buildStep4Hours();
      case 4:
        return _buildStep5Summary();
      default:
        return const SizedBox();
    }
  }

  // ── STEP 1 ────────────────────────────────────────────────────────────────
  Widget _buildStep1Info() {
    // Categories should be loaded dynamically, but for now using ID-name map
    final categories = const [
      {'id': 'barber', 'name': 'Barber'},
      {'id': 'beauty', 'name': 'Beauty'},
      {'id': 'fitness', 'name': 'Fitness'},
      {'id': 'medical', 'name': 'Medical'},
      {'id': 'auto', 'name': 'Auto'},
      {'id': 'photography', 'name': 'Photography'},
      {'id': 'cleaning', 'name': 'Cleaning'},
    ];

    return Form(
      key: _infoFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildInputLabel('Business Name'),
          TextFormField(
            initialValue: _data.businessName,
            decoration: _inputDecoration('e.g. Master Cut Barber Shop'),
            validator: (v) =>
                v == null || v.trim().isEmpty ? 'Enter business name' : null,
            onSaved: (v) => _data.businessName = v!.trim(),
          ),
          const SizedBox(height: 16),
          _buildInputLabel('Category'),
          DropdownButtonFormField<String>(
            initialValue: _data.category,
            decoration: _inputDecoration('Select category'),
            items: categories
                .map(
                  (cat) => DropdownMenuItem(
                    value: cat['id'],
                    child: Text(cat['name']!),
                  ),
                )
                .toList(),
            onChanged: (v) => setState(() => _data.category = v!),
          ),
          const SizedBox(height: 16),
          _buildInputLabel('Phone Number'),
          TextFormField(
            initialValue: _data.phoneNumber,
            keyboardType: TextInputType.phone,
            decoration: _inputDecoration('9XX XXX XXX or +2519XXXXXXXX'),
            validator: (v) =>
                AuthService.normalizeEthiopianPhone(v ?? '') == null
                ? 'Enter a valid Ethiopian phone'
                : null,
            onSaved: (v) => _data.phoneNumber = v!.trim(),
          ),
          const SizedBox(height: 16),
          _buildInputLabel('Location / Area'),
          DropdownButtonFormField<String>(
            initialValue: _data.location,
            decoration: _inputDecoration('Select location'),
            items: const [
              DropdownMenuItem(
                value: 'Bole, Addis Ababa',
                child: Text('📍 Bole, Addis Ababa'),
              ),
              DropdownMenuItem(
                value: 'Kazanchis, Addis Ababa',
                child: Text('📍 Kazanchis, Addis Ababa'),
              ),
              DropdownMenuItem(
                value: 'Piassa, Addis Ababa',
                child: Text('📍 Piassa, Addis Ababa'),
              ),
              DropdownMenuItem(
                value: 'Sarbet, Addis Ababa',
                child: Text('📍 Sarbet, Addis Ababa'),
              ),
              DropdownMenuItem(
                value: 'CMC, Addis Ababa',
                child: Text('📍 CMC, Addis Ababa'),
              ),
            ],
            onChanged: (v) => setState(() => _data.location = v!),
          ),
          const SizedBox(height: 16),
          _buildInputLabel('Description'),
          TextFormField(
            initialValue: _data.description,
            maxLines: 3,
            decoration: _inputDecoration(
              'Briefly describe your services, experience, and facilities...',
            ),
            onSaved: (v) => _data.description = v?.trim() ?? '',
          ),
        ],
      ),
    );
  }

  // ── STEP 2 ────────────────────────────────────────────────────────────────
  Widget _buildStep2Photos() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.infoSoft,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: AppColors.onInfoSoft,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'A cover photo helps customers choose you. You can add more photos later from Business → Photos.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.onInfoSoft,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        _buildInputLabel('Cover Photo (optional)'),
        _buildImagePickerBox(
          title: _data.coverPhoto != null
              ? 'Cover photo added'
              : 'Add a cover photo',
          subtitle: _data.coverPhoto != null
              ? 'Tap to choose another'
              : 'A wide photo of your place or your work',
          icon: Icons.add_photo_alternate_rounded,
          isUploaded: _data.coverPhoto != null,
          onTap: () async {
            final photo = await pickPhoto(context);
            if (photo != null && mounted) {
              setState(() => _data.coverPhoto = photo);
            }
          },
        ),
      ],
    );
  }

  Widget _buildImagePickerBox({
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isUploaded,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isUploaded ? AppColors.successSoft : AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isUploaded ? AppColors.success : AppColors.border,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isUploaded
                    ? AppColors.success.withValues(alpha: 0.1)
                    : AppColors.background,
                shape: BoxShape.circle,
              ),
              child: Icon(
                isUploaded ? Icons.check_circle_rounded : icon,
                color: isUploaded ? AppColors.success : AppColors.primary,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isUploaded
                          ? AppColors.onSuccessSoft
                          : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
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

  // ── STEP 3 ────────────────────────────────────────────────────────────────
  Widget _buildStep3Services() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Services List',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: _showAddServiceModal,
              icon: const Icon(Icons.add, size: 18, color: AppColors.onPrimary),
              label: const Text(
                'Add Service',
                style: TextStyle(
                  color: AppColors.onPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (_data.services.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Text(
              'No services yet. Tap "Add Service" to add your first service.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
          )
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _data.services.length,
            itemBuilder: (context, index) {
              final service = _data.services[index];
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            service.name,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${service.durationMinutes} mins • ${service.priceETB.toStringAsFixed(0)} ETB',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove service',
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        color: AppColors.error,
                        size: 20,
                      ),
                      onPressed: () =>
                          setState(() => _data.services.removeAt(index)),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  void _showAddServiceModal() {
    final nameCtrl = TextEditingController();
    final durationCtrl = TextEditingController(text: '30');
    final priceCtrl = TextEditingController(text: '300');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          top: 20,
          left: 20,
          right: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Add New Service',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: nameCtrl,
              decoration: _inputDecoration('Service Name (e.g. Beard Trim)'),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: durationCtrl,
                    keyboardType: TextInputType.number,
                    decoration: _inputDecoration('Duration (Mins)'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: priceCtrl,
                    keyboardType: TextInputType.number,
                    decoration: _inputDecoration('Price (ETB)'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () {
                  if (nameCtrl.text.trim().isEmpty) return;
                  final duration = int.tryParse(durationCtrl.text);
                  final price = double.tryParse(priceCtrl.text);
                  if (duration == null || duration < 5 || duration > 480) {
                    return;
                  }
                  if (price == null || price <= 0) return;
                  setState(() {
                    _data.services.add(
                      ServiceItem(
                        id: DateTime.now().millisecondsSinceEpoch.toString(),
                        name: nameCtrl.text.trim(),
                        durationMinutes: duration,
                        priceETB: price,
                      ),
                    );
                  });
                  Navigator.pop(ctx);
                },
                child: const Text(
                  'Save Service',
                  style: TextStyle(
                    color: AppColors.onPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── STEP 4 ────────────────────────────────────────────────────────────────
  Widget _buildStep4Hours() {
    final days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildInputLabel('Working Days'),
        Wrap(
          spacing: 8,
          children: days.map((day) {
            final selected = _data.workingDays.contains(day);
            return FilterChip(
              label: Text(day),
              selected: selected,
              selectedColor: AppColors.primary,
              labelStyle: TextStyle(
                color: selected ? AppColors.onPrimary : AppColors.textPrimary,
                fontWeight: FontWeight.bold,
              ),
              onSelected: (sel) {
                setState(() {
                  if (sel) {
                    _data.workingDays.add(day);
                    _data.daysOff.remove(day);
                  } else {
                    _data.workingDays.remove(day);
                    _data.daysOff.add(day);
                  }
                });
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 20),
        _buildInputLabel('Operating Hours'),
        Row(
          children: [
            Expanded(
              child: _buildTimePickerTile(
                'Opening',
                _data.openingTime,
                (t) => setState(() => _data.openingTime = t),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildTimePickerTile(
                'Closing',
                _data.closingTime,
                (t) => setState(() => _data.closingTime = t),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'Daily Lunch / Break Time',
            style: TextStyle(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.bold,
            ),
          ),
          subtitle: const Text(
            'Block automatic bookings during break time',
            style: TextStyle(color: AppColors.textSecondary),
          ),
          value: _data.enableLunchBreak,
          activeThumbColor: AppColors.primary,
          onChanged: (v) => setState(() => _data.enableLunchBreak = v),
        ),
        if (_data.enableLunchBreak)
          Row(
            children: [
              Expanded(
                child: _buildTimePickerTile(
                  'Break Start',
                  _data.breakStart,
                  (t) => setState(() => _data.breakStart = t),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildTimePickerTile(
                  'Break End',
                  _data.breakEnd,
                  (t) => setState(() => _data.breakEnd = t),
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildTimePickerTile(
    String title,
    TimeOfDay time,
    ValueChanged<TimeOfDay> onSelected,
  ) {
    return InkWell(
      onTap: () async {
        final picked = await showTimePicker(
          context: context,
          initialTime: time,
        );
        if (picked != null) onSelected(picked);
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  time.format(context),
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                const Icon(
                  Icons.access_time,
                  size: 16,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── STEP 5 ────────────────────────────────────────────────────────────────
  Widget _buildStep5Summary() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Review Your Business Profile',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Double check your information before publishing.',
          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 16),
        _buildSummaryCard(
          stepIndex: 0,
          title: 'Business Details',
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _data.businessName.isEmpty
                    ? 'Unnamed Business'
                    : _data.businessName,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${_data.category} • ${_data.location}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              Text(
                _data.phoneNumber.isEmpty ? '—' : _data.phoneNumber,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        _buildSummaryCard(
          stepIndex: 2,
          title: 'Services (${_data.services.length})',
          content: Column(
            children: _data.services
                .map(
                  (s) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          s.name,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          '${s.priceETB.toStringAsFixed(0)} ETB (${s.durationMinutes}m)',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        _buildSummaryCard(
          stepIndex: 3,
          title: 'Working Hours',
          content: Text(
            '${_data.workingDays.join(", ")}\n'
            '${_data.openingTime.format(context)} - ${_data.closingTime.format(context)}',
            style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryCard({
    required int stepIndex,
    required String title,
    required Widget content,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: AppColors.textPrimary,
                ),
              ),
              TextButton(
                onPressed: _publishing ? null : () => _goToStep(stepIndex),
                child: const Text(
                  'Edit',
                  style: TextStyle(fontSize: 12, color: AppColors.primary),
                ),
              ),
            ],
          ),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 10),
          content,
        ],
      ),
    );
  }

  // ── BOTTOM BAR ────────────────────────────────────────────────────────────
  Widget _buildBottomNavigationBar() {
    final isLast = _currentStep == _totalSteps - 1;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          if (_currentStep > 0) ...[
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _publishing ? null : _prevStep,
              child: const Text(
                'Back',
                style: TextStyle(color: AppColors.textPrimary),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: SizedBox(
              height: 48,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.onPrimary,
                  disabledBackgroundColor: AppColors.primary.withValues(
                    alpha: 0.5,
                  ),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _publishing
                    ? null
                    : (isLast ? _publishBusiness : _nextStep),
                child: _publishing
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.onPrimary,
                        ),
                      )
                    : Text(
                        isLast ? 'Publish My Business' : 'Continue',
                        style: const TextStyle(
                          color: AppColors.onPrimary,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── HELPERS ───────────────────────────────────────────────────────────────
  Widget _buildInputLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        label,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 13,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(
        fontSize: 13,
        color: AppColors.textPlaceholder,
      ),
      filled: true,
      fillColor: AppColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
    );
  }
}
