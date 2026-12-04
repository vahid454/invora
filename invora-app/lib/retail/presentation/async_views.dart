import 'package:material_ui/material_ui.dart';

import '../application/workspace.dart';
import '../domain/records.dart';
import 'design.dart';

class ResourceView extends StatefulWidget {
  final Future<Object?> Function() load;
  final Widget Function(BuildContext, Object?, VoidCallback) builder;
  const ResourceView({super.key, required this.load, required this.builder});
  @override
  State<ResourceView> createState() => _ResourceViewState();
}

class _ResourceViewState extends State<ResourceView> {
  late Future<Object?> request;
  @override
  void initState() {
    super.initState();
    request = widget.load();
  }

  void refresh() => setState(() => request = widget.load());
  @override
  Widget build(BuildContext context) => FutureBuilder<Object?>(
    future: request,
    builder: (context, r) {
      if (r.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (r.hasError) {
        return Center(
          child: SingleChildScrollView(
            child: Empty(
              title: 'Could not load this page',
              message: failureMessage(r.error!),
              icon: Icons.cloud_off_outlined,
              action: FilledButton(
                onPressed: refresh,
                child: const Text('Try again'),
              ),
            ),
          ),
        );
      }
      return widget.builder(context, r.data, refresh);
    },
  );
}

class PagedRecords extends StatefulWidget {
  final Workspace workspace;
  final String path, searchLabel, emptyTitle;
  final Json filters;
  final bool searchable;
  final ValueChanged<String>? onSearchChanged;
  final List<Widget> header;
  final Widget Function(BuildContext, Record, VoidCallback) row;
  const PagedRecords({
    super.key,
    required this.workspace,
    required this.path,
    required this.row,
    this.searchable = true,
    this.onSearchChanged,
    this.filters = const {},
    this.header = const [],
    this.searchLabel = 'Search',
    this.emptyTitle = 'No matching records',
  });
  @override
  State<PagedRecords> createState() => _PagedRecordsState();
}

class _PagedRecordsState extends State<PagedRecords> {
  late ListModel model;
  int seenRevision = 0, seenRefreshRevision = 0;
  String seenBranch = "";
  void workspaceChanged() {
    final changed =
        seenRevision != widget.workspace.revision ||
        seenBranch != widget.workspace.branchId;
    if (!changed && seenRefreshRevision == widget.workspace.refreshRevision) {
      return;
    }
    seenRevision = widget.workspace.revision;
    seenRefreshRevision = widget.workspace.refreshRevision;
    seenBranch = widget.workspace.branchId;
    if (changed) model.page = 1;
    model.load();
  }

  @override
  void initState() {
    super.initState();
    seenRefreshRevision = widget.workspace.refreshRevision;
    seenRevision = widget.workspace.revision;
    seenBranch = widget.workspace.branchId;
    widget.workspace.addListener(workspaceChanged);
    model = ListModel(widget.workspace, widget.path, filters: widget.filters)
      ..load();
  }

  @override
  void didUpdateWidget(PagedRecords old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path ||
        old.filters.toString() != widget.filters.toString()) {
      model.filters = widget.filters;
      model.page = 1;
      model.load();
    }
  }

  @override
  void dispose() {
    widget.workspace.removeListener(workspaceChanged);
    model.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) => Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: RefreshIndicator(
          onRefresh: () {
            widget.workspace.revalidate(force: true);
            return model.lastLoad;
          },
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...widget.header,
                      if (widget.searchable)
                        TextField(
                          onChanged: (value) {
                            model.search(value);
                            widget.onSearchChanged?.call(value);
                          },
                          decoration: InputDecoration(
                            labelText: widget.searchLabel,
                            prefixIcon: const Icon(Icons.search_rounded),
                          ),
                        ),
                      const SizedBox(height: 12),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        children: [
                          Text(
                            model.hasLoaded
                                ? '${model.data.total} records'
                                : model.error != null
                                ? 'Records unavailable'
                                : 'Loading records…',
                            style: const TextStyle(fontSize: 12),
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
                      if (model.lastLoadedAt != null)
                        Text(
                          'Updated ${TimeOfDay.fromDateTime(model.lastLoadedAt!).format(context)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      if (model.loading)
                        const LinearProgressIndicator(minHeight: 2),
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
