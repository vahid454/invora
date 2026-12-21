import 'package:material_ui/material_ui.dart';

import '../application/workspace.dart';
import '../domain/records.dart';
import 'design.dart';
import 'retail_components.dart';

class ResourceView extends StatefulWidget {
  final Future<Object?> Function() load;

  /// Replace stale values while waiting, including when filters change.
  final Widget? placeholder;
  final Widget Function(BuildContext, Object?, VoidCallback) builder;

  /// Refresh data without replacing the screen's scroll/form/expansion state.
  final Object? refreshToken;
  const ResourceView({
    super.key,
    required this.load,
    this.placeholder,
    required this.builder,
    this.refreshToken,
  });
  @override
  State<ResourceView> createState() => _ResourceViewState();
}

class _ResourceViewState extends State<ResourceView> {
  late Future<Object?> request;
  Object? lastValue;
  bool hasValue = false;
  @override
  void initState() {
    super.initState();
    request = Future.sync(widget.load);
  }

  void refresh() {
    if (!mounted) return;
    final next = Future.sync(widget.load);
    setState(() {
      request = next;
    });
  }

  @override
  void didUpdateWidget(ResourceView old) {
    super.didUpdateWidget(old);
    if (old.refreshToken != widget.refreshToken) refresh();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Object?>(
    future: request,
    builder: (context, r) {
      final waiting = r.connectionState != ConnectionState.done;
      if (!waiting && !r.hasError) {
        lastValue = r.data;
        hasValue = true;
      }
      if (waiting && (!hasValue || widget.placeholder != null)) {
        return widget.placeholder ??
            const Center(child: SingleChildScrollView(child: LoadingSurface()));
      }
      final failure = r.hasError
          ? Center(
              child: SingleChildScrollView(
                child: Empty(
                  title: hasValue
                      ? 'Could not refresh this page'
                      : 'Could not load this page',
                  message: failureMessage(r.error!),
                  icon: Icons.cloud_off_outlined,
                  action: FilledButton(
                    onPressed: refresh,
                    child: const Text('Try again'),
                  ),
                ),
              ),
            )
          : null;
      if (!hasValue) return failure!;
      // Keep the child mounted even on a failed refresh. Stale data is visible
      // but cannot be acted on until the retry succeeds.
      return Stack(
        fit: StackFit.passthrough,
        children: [
          IgnorePointer(
            ignoring: waiting || r.hasError,
            child: ExcludeFocus(
              excluding: waiting || r.hasError,
              child: ExcludeSemantics(
                excluding: waiting || r.hasError,
                child: Opacity(
                  opacity: waiting || r.hasError ? 0.6 : 1,
                  child: widget.builder(context, lastValue, refresh),
                ),
              ),
            ),
          ),
          if (waiting)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(minHeight: 2),
            ),
          if (failure != null)
            Positioned.fill(
              child: ColoredBox(
                color: Theme.of(context).colorScheme.surface
                    .withValues(alpha: .94),
                child: failure,
              ),
            ),
        ],
      );
    },
  );
}

class PagedRecords extends StatefulWidget {
  final Workspace workspace;
  final String path, searchLabel, emptyTitle;
  final Json filters;
  final bool searchable;
  final Object? refreshToken;
  final String? searchValue;
  final ValueChanged<String>? onSearchChanged;
  final List<Widget> header;
  final List<Widget> Function(ListModel)? pageHeader;
  final List<String>? desktopColumns;
  final List<String> Function(Record)? desktopCells;
  final void Function(BuildContext, Record, VoidCallback)? onDesktopOpen;
  final void Function(BuildContext, Record)? onDesktopLongPress;

  /// Page-scoped controls share the same loading/error guard as record actions.
  final Widget Function(BuildContext, List<Record>, bool)? pageActions;
  final Widget Function(BuildContext, Record, VoidCallback) row;
  const PagedRecords({
    super.key,
    required this.workspace,
    required this.path,
    required this.row,
    this.searchable = true,
    this.refreshToken,
    this.searchValue,
    this.onSearchChanged,
    this.filters = const {},
    this.header = const [],
    this.pageHeader,
    this.desktopColumns,
    this.desktopCells,
    this.onDesktopOpen,
    this.onDesktopLongPress,
    this.pageActions,
    this.searchLabel = 'Search',
    this.emptyTitle = 'No matching records',
  });
  @override
  State<PagedRecords> createState() => _PagedRecordsState();
}

class _PagedRecordsState extends State<PagedRecords> {
  late ListModel model;
  late final searchInput = TextEditingController(
    text: widget.searchValue ?? widget.filters['search']?.toString() ?? '',
  );
  final scroll = ScrollController();
  Json get effectiveFilters => {
    ...widget.filters,
    if (widget.searchable) 'search': searchInput.text,
  };
  int seenRevision = 0, seenRefreshRevision = 0;
  String seenBranch = "";
  void workspaceChanged() {
    final changed =
        seenRevision != widget.workspace.revision ||
        seenBranch != widget.workspace.branchId;
    final branchChanged = seenBranch != widget.workspace.branchId;
    if (!changed && seenRefreshRevision == widget.workspace.refreshRevision) {
      return;
    }
    seenRevision = widget.workspace.revision;
    seenRefreshRevision = widget.workspace.refreshRevision;
    seenBranch = widget.workspace.branchId;
    if (branchChanged) model.page = 1;
    model.load();
  }

  @override
  void initState() {
    super.initState();
    seenRefreshRevision = widget.workspace.refreshRevision;
    seenRevision = widget.workspace.revision;
    seenBranch = widget.workspace.branchId;
    widget.workspace.addListener(workspaceChanged);
    model = ListModel(widget.workspace, widget.path, filters: effectiveFilters)
      ..load();
  }

  @override
  void didUpdateWidget(PagedRecords old) {
    super.didUpdateWidget(old);
    final searchChanged =
        widget.searchValue != null && widget.searchValue != searchInput.text;
    if (searchChanged) searchInput.text = widget.searchValue!;
    if (old.path != widget.path || old.workspace != widget.workspace) {
      old.workspace.removeListener(workspaceChanged);
      final size = model.size;
      model.dispose();
      if (old.workspace != widget.workspace) {
        searchInput.text =
            widget.searchValue ?? widget.filters['search']?.toString() ?? '';
      }
      seenRevision = widget.workspace.revision;
      seenRefreshRevision = widget.workspace.refreshRevision;
      seenBranch = widget.workspace.branchId;
      widget.workspace.addListener(workspaceChanged);
      model =
          ListModel(widget.workspace, widget.path, filters: effectiveFilters)
            ..size = size
            ..load();
    } else if (old.filters.toString() != widget.filters.toString() ||
        searchChanged) {
      model.filters = effectiveFilters;
      model.page = 1;
      model.load();
    } else if (old.refreshToken != widget.refreshToken) {
      model.load();
    }
  }

  @override
  void dispose() {
    widget.workspace.removeListener(workspaceChanged);
    model.dispose();
    searchInput.dispose();
    scroll.dispose();
    super.dispose();
  }

  Widget desktopTable(BuildContext context) {
    final blocked = model.loading || model.error != null;
    final table = Panel(
      padding: EdgeInsets.zero,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          showCheckboxColumn: false,
          columns: [
            for (final label in widget.desktopColumns!)
              DataColumn(label: Text(label)),
          ],
          rows: [
            for (final record in model.data.items)
              DataRow(
                onSelectChanged: widget.onDesktopOpen == null
                    ? null
                    : (_) => widget.onDesktopOpen!(context, record, model.load),
                onLongPress: widget.onDesktopLongPress == null
                    ? null
                    : () => widget.onDesktopLongPress!(context, record),
                cells: [
                  for (final value in widget.desktopCells!(record))
                    DataCell(
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 220),
                        child: Text(
                          value,
                          style: const TextStyle(
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
    return IgnorePointer(
      ignoring: blocked,
      child: ExcludeFocus(
        excluding: blocked,
        child: ExcludeSemantics(
          excluding: blocked,
          child: Opacity(opacity: blocked ? .6 : 1, child: table),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Ui.maxContent),
        child: RefreshIndicator(
          onRefresh: () {
            widget.workspace.revalidate(force: true);
            return model.lastLoad;
          },
          child: CustomScrollView(
            controller: scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...widget.header,
                      ...?widget.pageHeader?.call(model),
                      if (widget.searchable)
                        TextField(
                          controller: searchInput,
                          onChanged: (value) {
                            model.search(value);
                            widget.onSearchChanged?.call(value);
                          },
                          decoration: InputDecoration(
                            labelText: widget.searchLabel,
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: IconButton(
                              tooltip: 'Clear search',
                              onPressed: () {
                                searchInput.clear();
                                model.search('');
                                widget.onSearchChanged?.call('');
                              },
                              icon: const Icon(Icons.close_rounded, size: 18),
                            ),
                          ),
                        ),
                      const SizedBox(height: 6),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 12,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                model.hasLoaded
                                    ? '${model.data.total} records'
                                    : model.error != null
                                    ? 'Records unavailable'
                                    : 'Loading records…',
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              if (model.lastLoadedAt != null)
                                Text(
                                  'Updated ${TimeOfDay.fromDateTime(model.lastLoadedAt!).format(context)}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Refresh records',
                                onPressed: model.loading
                                    ? null
                                    : () => widget.workspace.revalidate(
                                        force: true,
                                      ),
                                icon: const Icon(Icons.refresh_rounded),
                              ),
                              const Text(
                                'Per page ',
                                style: TextStyle(fontSize: 12),
                              ),
                              Semantics(
                                label: 'Records per page',
                                child: DropdownButton<int>(
                                  value: model.size,
                                  items: [20, 50, 100]
                                      .map(
                                        (v) => DropdownMenuItem(
                                          value: v,
                                          child: Text('$v'),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (v) => model.pageSize(v!),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      if (model.error != null) ...[
                        InfoBox(
                          '${model.error!}${model.hasLoaded ? ' Showing previously loaded records. Refresh before taking action.' : ''}',
                          error: true,
                        ),
                        OutlinedButton.icon(
                          onPressed: model.load,
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Retry loading records'),
                        ),
                      ],
                      if (model.loading)
                        const LinearProgressIndicator(minHeight: 2),
                      if (widget.pageActions != null)
                        widget.pageActions!(
                          context,
                          model.data.items,
                          model.hasLoaded &&
                              !model.loading &&
                              model.error == null,
                        ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),
              if (!model.loading &&
                  model.data.items.isEmpty &&
                  model.error == null)
                SliverToBoxAdapter(
                  child: Empty(
                    title: widget.emptyTitle,
                    message: 'Change the filters or add your first record.',
                  ),
                ),
              if (widget.desktopColumns != null &&
                  widget.desktopCells != null &&
                  MediaQuery.sizeOf(context).width >= Ui.desktop)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  sliver: SliverToBoxAdapter(child: desktopTable(context)),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  sliver: SliverList.builder(
                    itemCount: model.data.items.length,
                    itemBuilder: (context, i) => IgnorePointer(
                      ignoring: model.loading || model.error != null,
                      child: ExcludeSemantics(
                        excluding: model.loading || model.error != null,
                        child: Opacity(
                          opacity: (model.loading || model.error != null)
                              ? 0.6
                              : 1,
                          child: widget.row(
                            context,
                            model.data.items[i],
                            model.load,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                sliver: SliverToBoxAdapter(
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      TextButton.icon(
                        onPressed: model.page == 1 || model.loading
                            ? null
                            : () => model.paginate(model.page - 1),
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        label: const Text('Previous'),
                      ),
                      Text(
                        'Page ${model.page}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      TextButton.icon(
                        onPressed: !model.data.hasNext || model.loading
                            ? null
                            : () => model.paginate(model.page + 1),
                        icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                        label: const Text('Next'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
