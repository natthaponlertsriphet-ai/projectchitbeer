import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import 'thai_calendar_widget.dart';

class DateRangePresetSpec {
  final String id;
  final String label;
  final DateTime? start;
  final DateTime? end;
  final String preview;

  const DateRangePresetSpec({
    required this.id,
    required this.label,
    required this.start,
    required this.end,
    required this.preview,
  });
}

class DateRangeSelection {
  final String preset;
  final DateTime? start;
  final DateTime? end;

  const DateRangeSelection({
    required this.preset,
    this.start,
    this.end,
  });

  static const List<String> _thaiShortMonths = [
    'ม.ค.',
    'ก.พ.',
    'มี.ค.',
    'เม.ย.',
    'พ.ค.',
    'มิ.ย.',
    'ก.ค.',
    'ส.ค.',
    'ก.ย.',
    'ต.ค.',
    'พ.ย.',
    'ธ.ค.',
  ];

  static const List<String> _thaiFullMonths = [
    'มกราคม',
    'กุมภาพันธ์',
    'มีนาคม',
    'เมษายน',
    'พฤษภาคม',
    'มิถุนายน',
    'กรกฎาคม',
    'สิงหาคม',
    'กันยายน',
    'ตุลาคม',
    'พฤศจิกายน',
    'ธันวาคม',
  ];

  static String formatYmd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String formatShortThai(DateTime d, {bool includeYear = true}) {
    final mon = _thaiShortMonths[d.month - 1];
    final yr = d.year + 543;
    return includeYear ? '${d.day} $mon $yr' : '${d.day} $mon';
  }

  static String formatMonthTitle(int year, int month) =>
      '${_thaiFullMonths[month - 1]} ${year + 543}';

  static DateTime _stripTime(DateTime d) => DateTime(d.year, d.month, d.day);

  static List<DateRangePresetSpec> buildPresets([DateTime? nowOverride]) {
    final now = _stripTime(nowOverride ?? DateTime.now());
    final y = now.year;
    final m = now.month;
    final d = now.day;

    final yesterday = DateTime(y, m, d - 1);
    // Dart weekday: Mon=1..Sun=7 -> 0..6
    final dowMon = now.weekday - 1;
    final thisWeekStart = DateTime(y, m, d - dowMon);
    final thisWeekEnd = thisWeekStart.add(const Duration(days: 6));
    final lastWeekStart = thisWeekStart.subtract(const Duration(days: 7));
    final lastWeekEnd = thisWeekStart.subtract(const Duration(days: 1));

    final thisMonthStart = DateTime(y, m, 1);
    final thisMonthEnd = DateTime(y, m + 1, 0);
    final lastMonthStart = DateTime(y, m - 1, 1);
    final lastMonthEnd = DateTime(y, m, 0);

    final thisYearStart = DateTime(y, 1, 1);
    final thisYearEnd = DateTime(y, 12, 31);
    final lastYearStart = DateTime(y - 1, 1, 1);
    final lastYearEnd = DateTime(y - 1, 12, 31);

    DateRangePresetSpec mk(String id, String label, DateTime? s, DateTime? e) {
      final sel = DateRangeSelection(preset: id, start: s, end: e);
      return DateRangePresetSpec(
        id: id,
        label: label,
        start: s,
        end: e,
        preview: id == 'all' ? 'ทุกช่วงเวลา' : sel.displayLabel,
      );
    }

    return [
      mk('today', 'วันนี้', now, now),
      mk('yesterday', 'เมื่อวาน', yesterday, yesterday),
      mk('this_week', 'สัปดาห์นี้', thisWeekStart, thisWeekEnd),
      mk('last_week', 'สัปดาห์ที่แล้ว', lastWeekStart, lastWeekEnd),
      mk('this_month', 'เดือนนี้', thisMonthStart, thisMonthEnd),
      mk('last_month', 'เดือนที่แล้ว', lastMonthStart, lastMonthEnd),
      mk('this_year', 'ปีนี้', thisYearStart, thisYearEnd),
      mk('last_year', 'ปีที่แล้ว', lastYearStart, lastYearEnd),
      mk('all', 'ทั้งหมด', null, null),
    ];
  }

  factory DateRangeSelection.fromPreset(String presetId, [DateTime? nowOverride]) {
    final presets = buildPresets(nowOverride);
    final found = presets.firstWhere(
      (p) => p.id == presetId,
      orElse: () => presets.last,
    );
    return DateRangeSelection(
      preset: found.id,
      start: found.start,
      end: found.end,
    );
  }

  String? get startIso => start != null ? formatYmd(start!) : null;
  String? get endIso => end != null ? formatYmd(end!) : null;

  bool get isAll => preset == 'all' || (start == null && end == null);

  bool matchesIsoDate(String ymd) {
    if (isAll) return true;
    if (ymd.isEmpty) return false;
    final s = startIso;
    final e = endIso;
    if (s != null && ymd.compareTo(s) < 0) return false;
    if (e != null && ymd.compareTo(e) > 0) return false;
    return true;
  }

  bool matchesDateTime(DateTime dt) => matchesIsoDate(formatYmd(dt));

  String get displayLabel {
    if (isAll) return 'ทั้งหมด (ทุกวัน)';
    if (start != null && (end == null || formatYmd(start!) == formatYmd(end!))) {
      return formatShortThai(start!, includeYear: true);
    }
    if (start != null && end != null) {
      final sameYear = start!.year == end!.year;
      return '${formatShortThai(start!, includeYear: !sameYear)} – ${formatShortThai(end!, includeYear: true)}';
    }
    return formatShortThai((start ?? end)!, includeYear: true);
  }
}

Future<DateRangeSelection?> showModernDateRangeDialog({
  required BuildContext context,
  required DateRangeSelection initial,
  Map<String, CalendarDayMarker> markersByDate = const {},
}) {
  return showDialog<DateRangeSelection>(
    context: context,
    builder: (dialogCtx) {
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
        backgroundColor: Colors.transparent,
        elevation: 0,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ModernDateRangePanel(
            initial: initial,
            markersByDate: markersByDate,
            isInline: false,
            onCancel: () => Navigator.of(dialogCtx).pop(),
            onConfirm: (sel) => Navigator.of(dialogCtx).pop(sel),
          ),
        ),
      );
    },
  );
}

/// Top Quick Links + Input Field Trigger matching the reference design header bar.
class DateRangeToolbar extends StatelessWidget {
  final DateRangeSelection selection;
  final ValueChanged<DateRangeSelection> onChanged;
  final Map<String, CalendarDayMarker> markersByDate;
  final bool showTriggerButton;

  const DateRangeToolbar({
    super.key,
    required this.selection,
    required this.onChanged,
    this.markersByDate = const {},
    this.showTriggerButton = true,
  });

  static const Color accentBlue = Color(0xFF1D8CF8);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final presets = DateRangeSelection.buildPresets();
    const quickIds = [
      'today',
      'yesterday',
      'this_week',
      'last_week',
      'this_month',
      'last_month',
      'all',
    ];
    final quickSpecs = quickIds
        .map((id) => presets.firstWhere((x) => x.id == id))
        .toList();

    final quickBar = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: quickSpecs.map((spec) {
          final isActive = selection.preset == spec.id;
          return Padding(
            padding: const EdgeInsets.only(right: 4),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => onChanged(
                DateRangeSelection(
                  preset: spec.id,
                  start: spec.start,
                  end: spec.end,
                ),
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: isActive
                      ? accentBlue.withValues(alpha: p.isDark ? 0.18 : 0.12)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  spec.label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                    color: isActive ? accentBlue : p.textMuted,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );

    if (!showTriggerButton) {
      return quickBar;
    }

    final triggerBtn = InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () async {
        final picked = await showModernDateRangeDialog(
          context: context,
          initial: selection,
          markersByDate: markersByDate,
        );
        if (picked != null) {
          onChanged(picked);
        }
      },
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: p.bgSurface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.borderStrong, width: 1.4),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.calendar_today_outlined, size: 15, color: accentBlue),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                selection.displayLabel,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: p.textPrimary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: p.textMuted),
          ],
        ),
      ),
    );

    final isWide = MediaQuery.sizeOf(context).width >= 760;
    if (isWide) {
      return Row(
        children: [
          Expanded(child: quickBar),
          const SizedBox(width: 12),
          triggerBtn,
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: triggerBtn),
          ],
        ),
        const SizedBox(height: 8),
        quickBar,
      ],
    );
  }
}

/// Full Date Range Picker Panel matching the reference image:
/// Left presets + Dual-Month (or responsive Single-Month) Monday-first grid + Bottom range boxes & Cancel/Confirm.
class ModernDateRangePanel extends StatefulWidget {
  final DateRangeSelection initial;
  final Map<String, CalendarDayMarker> markersByDate;
  final bool isInline;
  final VoidCallback? onCancel;
  final ValueChanged<DateRangeSelection> onConfirm;
  final ValueChanged<DateRangeSelection>? onDraftChanged;

  const ModernDateRangePanel({
    super.key,
    required this.initial,
    this.markersByDate = const {},
    this.isInline = false,
    this.onCancel,
    required this.onConfirm,
    this.onDraftChanged,
  });

  @override
  State<ModernDateRangePanel> createState() => _ModernDateRangePanelState();
}

class _ModernDateRangePanelState extends State<ModernDateRangePanel> {
  static const Color _accentBlue = Color(0xFF1D8CF8);
  static const List<String> _weekdaysMon = ['จ', 'อ', 'พ', 'พฤ', 'ศ', 'ส', 'อา'];

  late String _draftPreset;
  DateTime? _draftStart;
  DateTime? _draftEnd;
  late int _viewYear;
  late int _viewMonth;
  bool _pickingEnd = false;

  @override
  void initState() {
    super.initState();
    _syncFromSelection(widget.initial);
  }

  @override
  void didUpdateWidget(covariant ModernDateRangePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final initialChanged = oldWidget.initial.preset != widget.initial.preset ||
        oldWidget.initial.startIso != widget.initial.startIso ||
        oldWidget.initial.endIso != widget.initial.endIso;
    if (widget.isInline && initialChanged) {
      final matchesDraft = _draftPreset == widget.initial.preset &&
          (_draftStart != null ? DateRangeSelection.formatYmd(_draftStart!) : null) ==
              widget.initial.startIso &&
          (_draftEnd != null ? DateRangeSelection.formatYmd(_draftEnd!) : null) ==
              widget.initial.endIso;
      if (!matchesDraft) {
        _syncFromSelection(widget.initial);
      }
    }
  }

  void _syncFromSelection(DateRangeSelection sel) {
    final now = DateTime.now();
    _draftPreset = sel.preset;
    _draftStart = sel.start;
    _draftEnd = sel.end;
    _viewYear = sel.start?.year ?? now.year;
    _viewMonth = sel.start?.month ?? now.month;
    _pickingEnd = false;
  }

  DateRangeSelection _currentSelection() => DateRangeSelection(
        preset: _draftPreset,
        start: _draftStart,
        end: _draftEnd,
      );

  void _shiftMonth(int delta) {
    final dt = DateTime(_viewYear, _viewMonth + delta, 1);
    setState(() {
      _viewYear = dt.year;
      _viewMonth = dt.month;
    });
  }

  void _selectPreset(DateRangePresetSpec spec) {
    setState(() {
      _draftPreset = spec.id;
      _draftStart = spec.start;
      _draftEnd = spec.end;
      _pickingEnd = false;
      if (spec.start != null) {
        _viewYear = spec.start!.year;
        _viewMonth = spec.start!.month;
      }
    });
    final sel = _currentSelection();
    widget.onDraftChanged?.call(sel);
  }

  void _handleTapDate(DateTime tapped) {
    final clean = DateTime(tapped.year, tapped.month, tapped.day);
    setState(() {
      if (!_pickingEnd || _draftStart == null) {
        _draftStart = clean;
        _draftEnd = clean;
        _draftPreset = 'custom';
        _pickingEnd = true;
      } else {
        if (clean.isBefore(_draftStart!)) {
          _draftEnd = _draftStart;
          _draftStart = clean;
        } else {
          _draftEnd = clean;
        }
        _draftPreset = 'custom';
        _pickingEnd = false;
      }
    });
    final sel = _currentSelection();
    widget.onDraftChanged?.call(sel);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final presets = DateRangeSelection.buildPresets();
    final screenW = MediaQuery.sizeOf(context).width;
    final showSidebar = screenW >= 760;
    final showTwoMonths = screenW >= 620;

    final nextMonthDt = DateTime(_viewYear, _viewMonth + 1, 1);

    final startLabel = (_draftPreset == 'all' && _draftStart == null)
        ? 'ทั้งหมด'
        : (_draftStart != null
            ? DateRangeSelection.formatShortThai(_draftStart!, includeYear: true)
            : 'วันเริ่มต้น');
    final endLabel = (_draftPreset == 'all' && _draftEnd == null)
        ? 'ทั้งหมด'
        : (_draftEnd != null
            ? DateRangeSelection.formatShortThai(_draftEnd!, includeYear: true)
            : 'วันสิ้นสุด');

    final mainColumn = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!showSidebar) _buildMobilePresetStrip(context, presets),
        if (showTwoMonths)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _buildMonthPane(context, _viewYear, _viewMonth),
                ),
                VerticalDivider(width: 1, thickness: 1, color: p.borderSubtle),
                Expanded(
                  child: _buildMonthPane(
                    context,
                    nextMonthDt.year,
                    nextMonthDt.month,
                  ),
                ),
              ],
            ),
          )
        else
          _buildMonthPane(context, _viewYear, _viewMonth),
        Divider(height: 1, thickness: 1, color: p.borderSubtle),
        _buildFooter(context, startLabel, endLabel, presets),
      ],
    );

    return Container(
      decoration: BoxDecoration(
        color: p.bgSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.borderSubtle),
        boxShadow: widget.isInline
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: p.isDark ? 0.5 : 0.18),
                  blurRadius: 36,
                  offset: const Offset(0, 16),
                ),
              ],
      ),
      clipBehavior: Clip.antiAlias,
      child: showSidebar
          ? IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 224,
                    child: _buildSidebarPresets(context, presets),
                  ),
                  VerticalDivider(width: 1, thickness: 1, color: p.borderSubtle),
                  Expanded(child: mainColumn),
                ],
              ),
            )
          : (widget.isInline ? mainColumn : SingleChildScrollView(child: mainColumn)),
    );
  }

  Widget _buildSidebarPresets(
    BuildContext context,
    List<DateRangePresetSpec> presets,
  ) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: presets.map((spec) {
          final isActive = _draftPreset == spec.id;
          return Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: InkWell(
              borderRadius: BorderRadius.circular(9),
              onTap: () => _selectPreset(spec),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                decoration: BoxDecoration(
                  color: isActive
                      ? _accentBlue.withValues(alpha: p.isDark ? 0.18 : 0.11)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      spec.label,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                        color: isActive ? _accentBlue : p.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        spec.preview,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                          color: isActive ? _accentBlue : p.textMuted,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildMobilePresetStrip(
    BuildContext context,
    List<DateRangePresetSpec> presets,
  ) {
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.borderSubtle)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: presets.map((spec) {
            final isActive = _draftPreset == spec.id;
            return Padding(
              padding: const EdgeInsets.only(right: 6),
              child: InkWell(
                borderRadius: BorderRadius.circular(9),
                onTap: () => _selectPreset(spec),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                  decoration: BoxDecoration(
                    color: isActive
                        ? _accentBlue.withValues(alpha: p.isDark ? 0.2 : 0.12)
                        : p.bgCanvas,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: isActive ? _accentBlue : p.borderSubtle,
                    ),
                  ),
                  child: Text(
                    spec.label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                      color: isActive ? _accentBlue : p.textPrimary,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildMonthPane(BuildContext context, int year, int month) {
    final p = context.palette;
    final firstDt = DateTime(year, month, 1);
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final leading = firstDt.weekday - 1; // Mon=0..Sun=6
    final prevMonthLastDay = DateTime(year, month, 0).day;

    final todayIso = DateRangeSelection.formatYmd(DateTime.now());
    final startIso =
        _draftStart != null ? DateRangeSelection.formatYmd(_draftStart!) : null;
    final endIso =
        _draftEnd != null ? DateRangeSelection.formatYmd(_draftEnd!) : null;
    final rangeBandColor =
        _accentBlue.withValues(alpha: p.isDark ? 0.20 : 0.12);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Month switcher header (< Month Year >)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'เดือนก่อนหน้า',
                onPressed: () => _shiftMonth(-1),
                icon: Icon(Icons.chevron_left_rounded, size: 20, color: p.textSecondary),
              ),
              Text(
                DateRangeSelection.formatMonthTitle(year, month),
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: p.textPrimary,
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'เดือนถัดไป',
                onPressed: () => _shiftMonth(1),
                icon: Icon(Icons.chevron_right_rounded, size: 20, color: p.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Weekday labels (จ อ พ พฤ ศ ส อา)
          Row(
            children: _weekdaysMon
                .map(
                  (w) => Expanded(
                    child: Center(
                      child: Text(
                        w,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: p.textMuted,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 6),
          // 6 rows x 7 cols = 42 cells
          for (var row = 0; row < 6; row++)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Row(
                children: List.generate(7, (col) {
                  final idx = row * 7 + col;
                  late final DateTime cellDate;
                  var isOutside = false;
                  if (idx < leading) {
                    final dNum = prevMonthLastDay - leading + 1 + idx;
                    cellDate = DateTime(year, month - 1, dNum);
                    isOutside = true;
                  } else if (idx >= leading + daysInMonth) {
                    final dNum = idx - (leading + daysInMonth) + 1;
                    cellDate = DateTime(year, month + 1, dNum);
                    isOutside = true;
                  } else {
                    final dNum = idx - leading + 1;
                    cellDate = DateTime(year, month, dNum);
                  }

                  final iso = DateRangeSelection.formatYmd(cellDate);
                  final isToday = iso == todayIso;
                  final isStart = startIso != null && iso == startIso;
                  final isEnd = endIso != null && iso == endIso;
                  final isSingleDay = isStart && isEnd;
                  final inRange = startIso != null &&
                      endIso != null &&
                      iso.compareTo(startIso) > 0 &&
                      iso.compareTo(endIso) < 0;

                  final marker = !isOutside ? widget.markersByDate[iso] : null;
                  final hasMarker =
                      (marker?.hasNormal == true) || (marker?.hasLate == true);

                  return Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _handleTapDate(cellDate),
                      child: SizedBox(
                        height: 36,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            // Continuous range highlight bar
                            if (inRange || (isStart && !isSingleDay) || (isEnd && !isSingleDay))
                              Positioned.fill(
                                top: 2,
                                bottom: 2,
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: (inRange || isEnd)
                                              ? rangeBandColor
                                              : Colors.transparent,
                                          borderRadius: (inRange && col == 0)
                                              ? const BorderRadius.horizontal(
                                                  left: Radius.circular(999),
                                                )
                                              : BorderRadius.zero,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: (inRange || isStart)
                                              ? rangeBandColor
                                              : Colors.transparent,
                                          borderRadius: (inRange && col == 6)
                                              ? const BorderRadius.horizontal(
                                                  right: Radius.circular(999),
                                                )
                                              : BorderRadius.zero,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            // Day circle pill
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: (isStart || isEnd)
                                    ? _accentBlue
                                    : Colors.transparent,
                                border: Border.all(
                                  color: (isStart || isEnd)
                                      ? _accentBlue
                                      : (isToday
                                          ? _accentBlue
                                          : Colors.transparent),
                                  width: 1.5,
                                ),
                                boxShadow: (isStart || isEnd)
                                    ? [
                                        BoxShadow(
                                          color: _accentBlue.withValues(alpha: 0.32),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  Text(
                                    '${cellDate.day}',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: (isStart || isEnd || isToday || inRange)
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: (isStart || isEnd)
                                          ? Colors.white
                                          : (inRange
                                              ? _accentBlue
                                              : (isOutside
                                                  ? p.textMuted.withValues(alpha: 0.55)
                                                  : p.textPrimary)),
                                      fontFeatures: const [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                  if (hasMarker)
                                    Positioned(
                                      bottom: 3,
                                      child: Container(
                                        width: 4,
                                        height: 4,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: (isStart || isEnd)
                                              ? Colors.white
                                              : (marker?.hasLate == true
                                                  ? p.statusLate
                                                  : p.statusNormal),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFooter(
    BuildContext context,
    String startLabel,
    String endLabel,
    List<DateRangePresetSpec> presets,
  ) {
    final p = context.palette;
    final screenW = MediaQuery.sizeOf(context).width;
    final isNarrow = screenW < 520;

    Widget dateBox(String text, bool active) {
      return Container(
        height: 36,
        constraints: const BoxConstraints(minWidth: 108),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: p.bgSurface,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: active ? _accentBlue : p.borderStrong,
            width: active ? 1.4 : 1.0,
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: p.textPrimary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      );
    }

    final rangeBoxes = Row(
      mainAxisSize: isNarrow ? MainAxisSize.max : MainAxisSize.min,
      children: [
        if (isNarrow)
          Expanded(child: dateBox(startLabel, !_pickingEnd && _draftStart != null))
        else
          dateBox(startLabel, !_pickingEnd && _draftStart != null),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Text('–', style: TextStyle(color: p.textMuted, fontWeight: FontWeight.w600)),
        ),
        if (isNarrow)
          Expanded(child: dateBox(endLabel, _pickingEnd))
        else
          dateBox(endLabel, _pickingEnd),
      ],
    );

    final actionButtons = Row(
      mainAxisSize: isNarrow ? MainAxisSize.max : MainAxisSize.min,
      children: [
        if (isNarrow)
          Expanded(
            child: OutlinedButton(
              onPressed: () {
                if (widget.isInline) {
                  final tm = presets.firstWhere((x) => x.id == 'this_month');
                  _selectPreset(tm);
                } else {
                  widget.onCancel?.call();
                }
              },
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 36),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
              ),
              child: Text(widget.isInline ? 'รีเซ็ตเดือนนี้' : 'ยกเลิก'),
            ),
          )
        else
          OutlinedButton(
            onPressed: () {
              if (widget.isInline) {
                final tm = presets.firstWhere((x) => x.id == 'this_month');
                _selectPreset(tm);
              } else {
                widget.onCancel?.call();
              }
            },
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(84, 36),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
            ),
            child: Text(widget.isInline ? 'รีเซ็ตเดือนนี้' : 'ยกเลิก'),
          ),
        const SizedBox(width: 8),
        if (isNarrow)
          Expanded(
            child: ElevatedButton(
              onPressed: () {
                setState(() => _pickingEnd = false);
                widget.onConfirm(_currentSelection());
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _accentBlue,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 36),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
              ),
              child: Text(widget.isInline ? 'ใช้ช่วงเวลานี้' : 'ยืนยัน'),
            ),
          )
        else
          ElevatedButton(
            onPressed: () {
              setState(() => _pickingEnd = false);
              widget.onConfirm(_currentSelection());
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: _accentBlue,
              foregroundColor: Colors.white,
              minimumSize: const Size(92, 36),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
            ),
            child: Text(widget.isInline ? 'ใช้ช่วงเวลานี้' : 'ยืนยัน'),
          ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: isNarrow
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                rangeBoxes,
                const SizedBox(height: 10),
                actionButtons,
              ],
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                rangeBoxes,
                actionButtons,
              ],
            ),
    );
  }
}
