import 'dart:async' show unawaited;

import 'package:material_ui/material_ui.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart';

import 'auth_session.dart';
import 'mapbox_map_view.dart';
import 'district_lookup.dart';
import 'mapinsider_game.dart';

class MapPlace {
  const MapPlace({required this.name, required this.point});

  final String name;
  final Point point;
}

class MapInsiderUi extends StatefulWidget {
  const MapInsiderUi({
    required this.cityViewports,
    required this.mapViewBuilder,
    required this.mapboxlayerKeys,
    required this.selectedMapboxlayerKeys,
    required this.difficultyKeys,
    required this.selectedDifficulties,
    required this.availablePlaceCount,
    required this.targetCount,
    required this.remainingTargets,
    required this.selectedTarget,
    required this.isSubmittingGuess,
    required this.selectedCity,
    required this.showDistricts,
    required this.showPoints,
    required this.districtModeEnabled,
    required this.hitModeEnabled,
    required this.districtNames,
    required this.selectedDistrict,
    required this.guessTimerScope,
    required this.timeLimitSeconds,
    this.groupPlayers = const [],
    this.groupCurrentPlayerIndex = 0,
    this.groupScores = const {},
    this.completedGroupPlayerScore,
    this.showGroupSummary = false,
    required this.onToggleCategory,
    required this.onToggleMapboxlayer,
    required this.onToggleDistricts,
    required this.onTogglePoints,
    required this.onToggleDistrictMode,
    required this.onToggleHitMode,
    required this.onSelectDistrict,
    required this.onGuessTimerScopeChanged,
    required this.onTimeLimitChanged,
    this.onStartGroup,
    this.onNextGroupPlayer,
    this.onShowGroupSummary,
    this.onFinishGroup,
    required this.onPrepareNewRound,
    required this.onSelectTarget,
    required this.onSelectCity,
    required this.onMapCreated,
    required this.onStyleLoaded,
    this.session,
    this.onLogin,
    this.onLogout,
    this.isAuthenticating = false,
    this.authError,
    super.key,
  });

  final Map<String, CameraViewportState> cityViewports;
  final MapViewBuilder mapViewBuilder;
  final Iterable<String> mapboxlayerKeys;
  final Set<String> selectedMapboxlayerKeys;
  final Iterable<String> difficultyKeys;
  final Set<String> selectedDifficulties;
  final int availablePlaceCount;
  final int targetCount;
  final List<MapPlace> remainingTargets;
  final MapPlace? selectedTarget;
  final bool isSubmittingGuess;
  final String selectedCity;
  final bool showDistricts;
  final bool showPoints;
  final bool districtModeEnabled;
  final bool hitModeEnabled;
  final List<String> districtNames;
  final String? selectedDistrict;
  final GuessTimerScope guessTimerScope;
  final int timeLimitSeconds;
  final List<String> groupPlayers;
  final int groupCurrentPlayerIndex;
  final Map<String, int> groupScores;
  final int? completedGroupPlayerScore;
  final bool showGroupSummary;
  final Future<void> Function(String category, bool selected) onToggleCategory;
  final Future<void> Function(String layer, bool selected) onToggleMapboxlayer;
  final Future<void> Function(bool showDistricts) onToggleDistricts;
  final Future<void> Function(bool showPoints) onTogglePoints;
  final Future<void> Function(bool enabled) onToggleDistrictMode;
  final Future<void> Function(bool enabled) onToggleHitMode;
  final void Function(String? district) onSelectDistrict;
  final ValueChanged<GuessTimerScope> onGuessTimerScopeChanged;
  final ValueChanged<int> onTimeLimitChanged;
  final Future<void> Function(List<String> playerNames)? onStartGroup;
  final Future<void> Function()? onNextGroupPlayer;
  final VoidCallback? onShowGroupSummary;
  final Future<void> Function()? onFinishGroup;
  final Future<void> Function({int? targetCount}) onPrepareNewRound;
  final Future<void> Function(MapPlace place) onSelectTarget;
  final Future<void> Function(String city) onSelectCity;
  final Future<void> Function(MapboxMap map) onMapCreated;
  final Future<void> Function(StyleLoadedEventData data) onStyleLoaded;
  final AuthSession? session;
  final Future<void> Function({
    required String email,
    required String password,
    String? nickname,
  })?
  onLogin;
  final Future<void> Function()? onLogout;
  final bool isAuthenticating;
  final String? authError;

  @override
  State<MapInsiderUi> createState() => _MapInsiderUiState();
}

class _MapInsiderUiState extends State<MapInsiderUi> {
  final _loginFormKey = GlobalKey<FormState>();
  final _loginController = TextEditingController();
  final _passwordController = TextEditingController();
  final _nicknameController = TextEditingController();
  bool _showLoginFields = false;
  bool _showRegistration = false;
  bool _showSettings = false;
  bool _showGameSettings = false;
  bool _isShowingGroupDialog = false;

  @override
  void initState() {
    super.initState();
    _scheduleGroupDialog();
  }

  @override
  void didUpdateWidget(covariant MapInsiderUi oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.completedGroupPlayerScore != widget.completedGroupPlayerScore ||
        oldWidget.showGroupSummary != widget.showGroupSummary ||
        oldWidget.groupCurrentPlayerIndex != widget.groupCurrentPlayerIndex) {
      _scheduleGroupDialog();
    }
  }

  @override
  void dispose() {
    _loginController.dispose();
    _passwordController.dispose();
    _nicknameController.dispose();
    super.dispose();
  }

  Future<void> _submitLogin() async {
    if (_loginFormKey.currentState?.validate() != true) return;
    await widget.onLogin?.call(
      email: _loginController.text.trim(),
      password: _passwordController.text,
    );
  }

  Future<void> _submitRegistration() async {
    if (_loginFormKey.currentState?.validate() != true) return;
    await widget.onLogin?.call(
      email: _loginController.text.trim(),
      password: _passwordController.text,
      nickname: _nicknameController.text.trim(),
    );
  }

  Future<void> _openGroupSetup() async {
    final playerNames = await showDialog<List<String>>(
      context: context,
      builder: (context) => const _GroupSetupDialog(),
    );
    if (playerNames != null && mounted) {
      await widget.onStartGroup?.call(playerNames);
    }
  }

  void _scheduleGroupDialog() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _isShowingGroupDialog) return;
      if (widget.showGroupSummary) {
        unawaited(_showGroupSummaryDialog());
      } else if (widget.completedGroupPlayerScore != null && widget.groupPlayers.isNotEmpty) {
        unawaited(_showGroupPlayerResultDialog());
      }
    });
  }

  Future<void> _showGroupPlayerResultDialog() async {
    _isShowingGroupDialog = true;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: _buildGroupPlayerResult,
      );
    } finally {
      _isShowingGroupDialog = false;
      if (mounted && (widget.showGroupSummary || widget.completedGroupPlayerScore != null)) {
        _scheduleGroupDialog();
      }
    }
  }

  Future<void> _showGroupSummaryDialog() async {
    _isShowingGroupDialog = true;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: _buildGroupSummary,
      );
    } finally {
      _isShowingGroupDialog = false;
      if (mounted && (widget.showGroupSummary || widget.completedGroupPlayerScore != null)) {
        _scheduleGroupDialog();
      }
    }
  }

  Widget _buildGroupPlayerResult(BuildContext dialogContext) {
    final isLastPlayer = widget.groupCurrentPlayerIndex == widget.groupPlayers.length - 1;
    return AlertDialog(
      key: const ValueKey('group-player-result'),
      title: Text('Wynik: ${widget.groupPlayers[widget.groupCurrentPlayerIndex]}'),
      content: Text('Zdobyte punkty: ${widget.completedGroupPlayerScore} pkt.'),
      actions: [
        FilledButton(
          key: const ValueKey('group-player-continue'),
          onPressed: isLastPlayer
              ? widget.onShowGroupSummary == null
                  ? null
                  : () {
                      Navigator.of(dialogContext).pop();
                      widget.onShowGroupSummary!();
                    }
              : widget.onNextGroupPlayer == null
              ? null
              : () {
                  Navigator.of(dialogContext).pop();
                  unawaited(widget.onNextGroupPlayer!());
                },
          child: Text(isLastPlayer ? 'Podsumowanie' : 'Dalej'),
        ),
      ],
    );
  }

  Widget _buildGroupSummary(BuildContext dialogContext) {
    final rankedPlayers = List<String>.of(widget.groupPlayers)
      ..sort((first, second) {
        final scoreComparison = (widget.groupScores[second] ?? 0).compareTo(widget.groupScores[first] ?? 0);
        return scoreComparison != 0
            ? scoreComparison
            : widget.groupPlayers.indexOf(first).compareTo(widget.groupPlayers.indexOf(second));
      });

    return AlertDialog(
      key: const ValueKey('group-summary'),
      title: const Text('Podsumowanie grupy'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var index = 0; index < rankedPlayers.length; index++)
                ListTile(
                  key: ValueKey('group-score-${rankedPlayers[index]}'),
                  dense: true,
                  leading: Text('${index + 1}.'),
                  title: Text(rankedPlayers[index]),
                  trailing: Text('${widget.groupScores[rankedPlayers[index]] ?? 0} pkt'),
                ),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: widget.onFinishGroup == null
              ? null
              : () {
                  Navigator.of(dialogContext).pop();
                  unawaited(widget.onFinishGroup!());
                },
          child: const Text('Zakończ'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 32,
        title: const Text('MapInsider'),
        actions: [
          IconButton(
            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            padding: EdgeInsets.zero,
            tooltip: _showSettings ? 'Zamknij ustawienia' : 'Ustawienia',
            onPressed: () => setState(() => _showSettings = !_showSettings),
            icon: Icon(
              _showSettings ? Icons.close : Icons.settings_outlined,
              size: 20,
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final sidebarWidth = constraints.maxWidth < 600 ? 160.0 : 240.0;
          final settingsPanelWidth = constraints.maxWidth < 360 ? constraints.maxWidth : 360.0;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: sidebarWidth,
                child: Material(
                  color: Theme.of(context).colorScheme.surface,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (widget.session == null) ...[
                            if (!_showLoginFields)
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  FilledButton.icon(
                                    onPressed: widget.isAuthenticating || widget.onLogin == null
                                        ? null
                                        : () => setState(() => _showLoginFields = true),
                                    icon: widget.isAuthenticating
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(strokeWidth: 2),
                                          )
                                        : const Icon(Icons.login),
                                    label: const Text('Zaloguj'),
                                  ),
                                  OutlinedButton(
                                    onPressed:
                                        widget.isSubmittingGuess ||
                                            widget.groupPlayers.isNotEmpty ||
                                            widget.onStartGroup == null
                                        ? null
                                        : _openGroupSetup,
                                    child: const Text('Grupa'),
                                  ),
                                ],
                              )
                            else ...[
                              Form(
                                key: _loginFormKey,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    TextFormField(
                                      controller: _loginController,
                                      textInputAction: TextInputAction.next,
                                      autofillHints: const [
                                        AutofillHints.username,
                                        AutofillHints.email,
                                      ],
                                      decoration: const InputDecoration(
                                        labelText: 'Użytkownik/Email',
                                      ),
                                      validator: (value) {
                                        if (value?.trim().isEmpty != false) {
                                          return 'Podaj użytkownika lub email';
                                        }
                                        return null;
                                      },
                                    ),
                                    const SizedBox(height: 8),
                                    TextFormField(
                                      controller: _passwordController,
                                      obscureText: true,
                                      textInputAction: _showRegistration ? TextInputAction.next : TextInputAction.done,
                                      autofillHints: const [AutofillHints.password],
                                      decoration: const InputDecoration(labelText: 'Hasło'),
                                      validator: (value) {
                                        if (value?.isEmpty != false) return 'Podaj hasło';
                                        return null;
                                      },
                                      onFieldSubmitted: (_) {
                                        if (!_showRegistration) _submitLogin();
                                      },
                                    ),
                                    if (_showRegistration) ...[
                                      const SizedBox(height: 8),
                                      TextFormField(
                                        controller: _nicknameController,
                                        maxLength: 30,
                                        textInputAction: TextInputAction.done,
                                        decoration: const InputDecoration(
                                          labelText: 'Nazwa użytkownika',
                                          hintText: 'Np. Mapownik',
                                        ),
                                        validator: (value) {
                                          final nickname = value?.trim() ?? '';
                                          if (nickname.isEmpty) {
                                            return 'Podaj nazwę użytkownika';
                                          }
                                          if (nickname.length < 2) {
                                            return 'Nazwa musi mieć co najmniej 2 znaki';
                                          }
                                          return null;
                                        },
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: 8),
                              FilledButton.icon(
                                onPressed: widget.isAuthenticating || widget.onLogin == null
                                    ? null
                                    : _showRegistration
                                    ? _submitRegistration
                                    : _submitLogin,
                                icon: widget.isAuthenticating
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Icon(Icons.login),
                                label: Text(_showRegistration ? 'Zarejestruj' : 'Zaloguj'),
                              ),
                              TextButton(
                                onPressed: widget.isAuthenticating
                                    ? null
                                    : () => setState(
                                        () => _showRegistration = !_showRegistration,
                                      ),
                                child: Text(
                                  _showRegistration ? 'Masz konto? Zaloguj' : 'Nie masz konta? Zarejestruj',
                                ),
                              ),
                            ],
                          ] else ...[
                            Text(
                              widget.session!.name,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            if (widget.session!.email != null)
                              Text(
                                widget.session!.email!,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            OutlinedButton.icon(
                              onPressed: widget.isAuthenticating ? null : widget.onLogout,
                              icon: widget.isAuthenticating
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Icon(Icons.logout),
                              label: const Text('Wyloguj'),
                            ),
                            OutlinedButton.icon(
                              onPressed:
                                  widget.isSubmittingGuess || widget.groupPlayers.isNotEmpty || widget.onStartGroup == null
                                  ? null
                                  : _openGroupSetup,
                              icon: const Icon(Icons.groups_outlined),
                              label: const Text('Grupa'),
                            ),
                          ],
                          if (widget.authError != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              widget.authError!,
                              style: TextStyle(color: Theme.of(context).colorScheme.error),
                            ),
                          ],
                          if (widget.groupPlayers.isNotEmpty &&
                              widget.completedGroupPlayerScore == null &&
                              !widget.showGroupSummary) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Teraz gra: ${widget.groupPlayers[widget.groupCurrentPlayerIndex]} '
                              '(${widget.groupCurrentPlayerIndex + 1}/${widget.groupPlayers.length})',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ],
                          const SizedBox(height: 16),
                          ExpansionTile(
                            initiallyExpanded: _showGameSettings,
                            onExpansionChanged: (expanded) => _showGameSettings = expanded,
                            title: const Text('Ustawienia gry'),
                            tilePadding: EdgeInsets.zero,
                            childrenPadding: EdgeInsets.zero,
                            children: [
                              const SizedBox(height: 8),
                              Text('Liczba miejsc', style: Theme.of(context).textTheme.titleMedium),
                              DropdownButton<int>(
                                value: widget.availablePlaceCount == 0 ? null : widget.targetCount,
                                isExpanded: true,
                                items: List.generate(
                                  widget.availablePlaceCount,
                                  (index) => DropdownMenuItem(
                                    value: index + 1,
                                    child: Text('${index + 1}'),
                                  ),
                                ),
                                onChanged: widget.availablePlaceCount == 0 || widget.isSubmittingGuess
                                    ? null
                                    : (count) async {
                                        if (count != null) {
                                          await widget.onPrepareNewRound(targetCount: count);
                                        }
                                      },
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text('Miejsca do zgadywania', style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 8),
                          RadioGroup<String>(
                            groupValue: widget.selectedTarget?.name,
                            onChanged: widget.isSubmittingGuess
                                ? (_) {}
                                : (name) {
                                    if (name == null) return;
                                    final place = widget.remainingTargets.where((item) => item.name == name).firstOrNull;
                                    if (place != null) unawaited(widget.onSelectTarget(place));
                                  },
                            child: Column(
                              children: [
                                for (final place in widget.remainingTargets)
                                  RadioListTile<String>(
                                    title: Text(place.name, overflow: TextOverflow.ellipsis),
                                    value: place.name,
                                    selected: widget.selectedTarget?.name == place.name,
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    visualDensity: const VisualDensity(horizontal: 0, vertical: -4),
                                  ),
                              ],
                            ),
                          ),
                          if (widget.selectedTarget != null && widget.districtNames.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            Text(
                              'Dzielnica celu (+${TopoGuessGame.districtGuessBonus}/−${TopoGuessGame.districtGuessBonus} pkt)',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            DropdownButton<String>(
                              value: widget.selectedDistrict,
                              isExpanded: true,
                              items: [
                                DropdownMenuItem(
                                  value: DistrictLookup.unknownAnswer,
                                  child: Text(DistrictLookup.unknownAnswer),
                                ),
                                for (final district in widget.districtNames)
                                  DropdownMenuItem(
                                    value: district,
                                    child: Text(district, overflow: TextOverflow.ellipsis),
                                  ),
                              ],
                              onChanged: widget.isSubmittingGuess
                                  ? null
                                  : (district) {
                                      if (district != null) widget.onSelectDistrict(district);
                                    },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const VerticalDivider(width: 1),
              Expanded(
                child: Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    Column(
                      children: [
                        SizedBox(
                          height: 64,
                          child: ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            scrollDirection: Axis.horizontal,
                            itemCount: widget.cityViewports.length,
                            separatorBuilder: (context, index) => const SizedBox(width: 8),
                            itemBuilder: (context, index) {
                              final city = widget.cityViewports.keys.elementAt(index);
                              return ChoiceChip(
                                label: Text(city),
                                selected: widget.selectedCity == city,
                                onSelected: (selected) async {
                                  if (selected && !widget.isSubmittingGuess) {
                                    await widget.onSelectCity(city);
                                  }
                                },
                              );
                            },
                          ),
                        ),
                        Expanded(
                          child: widget.mapViewBuilder(
                            widget.cityViewports[widget.selectedCity] ?? widget.cityViewports['Warszawa']!,
                            (map) => widget.onMapCreated(map),
                            (data) => widget.onStyleLoaded(data),
                          ),
                        ),
                      ],
                    ),
                    if (_showSettings)
                      Positioned.fill(
                        child: GestureDetector(
                          key: const ValueKey('settings-backdrop'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _showSettings = false),
                          child: const ColoredBox(color: Colors.black54),
                        ),
                      ),
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      top: 0,
                      bottom: 0,
                      right: _showSettings ? 0 : -settingsPanelWidth,
                      width: settingsPanelWidth,
                      child: Material(
                        color: Theme.of(context).colorScheme.surface,
                        elevation: 12,
                        child: SafeArea(
                          child: Column(
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(20, 8, 8, 8),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Ustawienia',
                                        style: Theme.of(context).textTheme.titleLarge,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Zamknij ustawienia',
                                      onPressed: () => setState(() => _showSettings = false),
                                      icon: const Icon(Icons.close),
                                    ),
                                  ],
                                ),
                              ),
                              const Divider(height: 1),
                              Expanded(
                                child: ListView(
                                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                                  children: [
                                    Text('Zakres czasu', style: Theme.of(context).textTheme.titleMedium),
                                    RadioGroup<GuessTimerScope>(
                                      groupValue: widget.guessTimerScope,
                                      onChanged: (scope) {
                                        if (scope != null) widget.onGuessTimerScopeChanged(scope);
                                      },
                                      child: Column(
                                        children: [
                                          RadioListTile<GuessTimerScope>(
                                            title: const Text('Runda'),
                                            value: GuessTimerScope.round,
                                            dense: true,
                                            contentPadding: EdgeInsets.zero,
                                          ),
                                          RadioListTile<GuessTimerScope>(
                                            title: const Text('Miejsce'),
                                            value: GuessTimerScope.place,
                                            dense: true,
                                            contentPadding: EdgeInsets.zero,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Text('Czas', style: Theme.of(context).textTheme.titleMedium),
                                    DropdownButton<int>(
                                      key: const ValueKey('round-time-limit'),
                                      value: widget.timeLimitSeconds,
                                      isExpanded: true,
                                      items: const [15, 30, 45, 60, 90, 120]
                                          .map(
                                            (seconds) => DropdownMenuItem(
                                              value: seconds,
                                              child: Text('$seconds s'),
                                            ),
                                          )
                                          .toList(),
                                      onChanged: widget.isSubmittingGuess
                                          ? null
                                          : (seconds) {
                                              if (seconds != null) widget.onTimeLimitChanged(seconds);
                                            },
                                    ),
                                    const SizedBox(height: 16),
                                    Text('Wyświetlanie', style: Theme.of(context).textTheme.titleMedium),
                                    CheckboxListTile(
                                      title: const Text('Pokaż punkty'),
                                      value: widget.showPoints,
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      controlAffinity: ListTileControlAffinity.leading,
                                      onChanged: widget.isSubmittingGuess
                                          ? null
                                          : (selected) async {
                                              if (selected != null) {
                                                await widget.onTogglePoints(selected);
                                              }
                                            },
                                    ),
                                    CheckboxListTile(
                                      title: const Text('Pokaż dzielnice'),
                                      value: widget.showDistricts,
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      controlAffinity: ListTileControlAffinity.leading,
                                      onChanged: widget.isSubmittingGuess
                                          ? null
                                          : (selected) async {
                                              if (selected != null) {
                                                await widget.onToggleDistricts(selected);
                                              }
                                            },
                                    ),
                                    const SizedBox(height: 12),
                                    Text('Tryby gry', style: Theme.of(context).textTheme.titleMedium),
                                    CheckboxListTile(
                                      title: const Text('Dzielnica'),
                                      value: widget.districtModeEnabled,
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      controlAffinity: ListTileControlAffinity.leading,
                                      onChanged: widget.isSubmittingGuess
                                          ? null
                                          : (enabled) async {
                                              if (enabled != null) {
                                                await widget.onToggleDistrictMode(enabled);
                                              }
                                            },
                                    ),
                                    CheckboxListTile(
                                      title: const Text('Trafienie'),
                                      value: widget.hitModeEnabled,
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      controlAffinity: ListTileControlAffinity.leading,
                                      onChanged: widget.isSubmittingGuess
                                          ? null
                                          : (enabled) async {
                                              if (enabled != null) {
                                                await widget.onToggleHitMode(enabled);
                                              }
                                            },
                                    ),
                                    const SizedBox(height: 12),
                                    Text('Trudność', style: Theme.of(context).textTheme.titleMedium),
                                    for (final category in widget.difficultyKeys)
                                      CheckboxListTile(
                                        title: Text(category),
                                        value: widget.selectedDifficulties.contains(category),
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        controlAffinity: ListTileControlAffinity.leading,
                                        onChanged: widget.isSubmittingGuess
                                            ? null
                                            : (selected) async {
                                                if (selected != null) {
                                                  await widget.onToggleCategory(category, selected);
                                                }
                                              },
                                      ),
                                    const SizedBox(height: 12),
                                    Text('Warstwy', style: Theme.of(context).textTheme.titleMedium),
                                    for (final layer in widget.mapboxlayerKeys)
                                      CheckboxListTile(
                                        key: ValueKey('mapbox-layer-$layer'),
                                        title: Text(layer),
                                        value: widget.selectedMapboxlayerKeys.contains(layer),
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        controlAffinity: ListTileControlAffinity.leading,
                                        onChanged: widget.isSubmittingGuess
                                            ? null
                                            : (selected) async {
                                                if (selected != null) {
                                                  await widget.onToggleMapboxlayer(layer, selected);
                                                }
                                              },
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _GroupSetupDialog extends StatefulWidget {
  const _GroupSetupDialog();

  @override
  State<_GroupSetupDialog> createState() => _GroupSetupDialogState();
}

class _GroupSetupDialogState extends State<_GroupSetupDialog> {
  final _formKey = GlobalKey<FormState>();
  final _playerControllers = [TextEditingController(), TextEditingController()];
  final _playerFocusNodes = [FocusNode(), FocusNode()];

  @override
  void dispose() {
    for (final controller in _playerControllers) {
      controller.dispose();
    }
    for (final focusNode in _playerFocusNodes) {
      focusNode.dispose();
    }
    super.dispose();
  }

  String? _validatePlayerName(int playerIndex, String? value) {
    final playerName = value?.trim() ?? '';
    if (playerName.isEmpty) return 'Podaj pseudonim.';

    final isDuplicate = _playerControllers.asMap().entries.any(
      (entry) => entry.key != playerIndex && entry.value.text.trim().toLowerCase() == playerName.toLowerCase(),
    );
    if (isDuplicate) return 'Pseudonimy muszą być unikatowe.';
    return null;
  }

  void _submit() {
    if (_formKey.currentState?.validate() != true) return;
    Navigator.of(context).pop(_playerControllers.map((controller) => controller.text.trim()).toList());
  }

  void _removePlayer(int index) {
    final controller = _playerControllers.removeAt(index);
    final focusNode = _playerFocusNodes.removeAt(index);
    setState(() {});
    controller.dispose();
    focusNode.dispose();
  }

  void _addPlayer() {
    final focusNode = FocusNode();
    _playerControllers.add(TextEditingController());
    _playerFocusNodes.add(focusNode);
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) focusNode.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tryb Grupa'),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Dodaj pseudonimy co najmniej dwóch graczy.'),
                const SizedBox(height: 16),
                for (var index = 0; index < _playerControllers.length; index++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            key: ValueKey('group-player-$index'),
                            controller: _playerControllers[index],
                            focusNode: _playerFocusNodes[index],
                            autofocus: index == 0,
                            textInputAction: index == _playerControllers.length - 1 ? TextInputAction.done : TextInputAction.next,
                            decoration: InputDecoration(labelText: 'Gracz ${index + 1}'),
                            validator: (value) => _validatePlayerName(index, value),
                            onFieldSubmitted: (_) {
                              if (index == _playerControllers.length - 1) _submit();
                            },
                          ),
                        ),
                        if (_playerControllers.length > 2)
                          IconButton(
                            tooltip: 'Usuń gracza ${index + 1}',
                            onPressed: () => _removePlayer(index),
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                      ],
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: _addPlayer,
                    icon: const Icon(Icons.add),
                    label: const Text('Dodaj gracza'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Anuluj'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Rozpocznij'),
        ),
      ],
    );
  }
}
