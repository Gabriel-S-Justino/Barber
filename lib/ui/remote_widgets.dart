import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../data/api_client.dart';
import 'brand_theme.dart';

void showError(BuildContext context, Object error) =>
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(errorMessage(error))));

String money(dynamic value) {
  final parts = (value?.toString() ?? '0.00').split('.');
  final integer = parts.first
      .replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.');
  return 'R\$ $integer,${(parts.length > 1 ? parts[1] : '').padRight(2, '0')}';
}

String dayKey(DateTime day) =>
    '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
String shortDate(DateTime day) =>
    '${day.day.toString().padLeft(2, '0')}/${day.month.toString().padLeft(2, '0')}/${day.year}';
String clock(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

Future<bool> confirmAction(
        BuildContext context, String title, String message) async =>
    await showDialog<bool>(
        context: context,
        builder: (context) =>
            AlertDialog(title: Text(title), content: Text(message), actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Voltar')),
              FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Confirmar'))
            ])) ??
    false;

Future<void> revealInvitation(BuildContext context, Json response,
        {required String tenant, required String email}) =>
    showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Convite criado'),
                content: SizedBox(
                    width: 420,
                    child: SingleChildScrollView(
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          const Text(
                              'Compartilhe por um canal seguro. O convite vale por 24 horas e é exibido apenas agora.'),
                          const SizedBox(height: 16),
                          Text('Barbearia: $tenant\nE-mail: $email'),
                          const SizedBox(height: 12),
                          SelectableText(response['invite_token'] as String),
                          const SizedBox(height: 12),
                          const Text(
                              'Para aceitar, a pessoa deve escolher “Tenho um convite” na tela de entrada.')
                        ]))),
                actions: [
                  TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(
                            text:
                                'Barbearia: $tenant\nE-mail: $email\nConvite: ${response['invite_token']}'));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Convite copiado.')));
                        }
                      },
                      icon: const Icon(Icons.copy_outlined),
                      label: const Text('Copiar')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Concluir'))
                ]));

class ErrorPanel extends StatelessWidget {
  const ErrorPanel({super.key, required this.error, required this.retry});
  final Object error;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => Center(
      child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_outlined, size: 36),
            const SizedBox(height: 14),
            Text(errorMessage(error), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
                onPressed: retry,
                icon: const Icon(Icons.refresh),
                label: const Text('Tentar novamente'))
          ])));
}

class ResourcePage extends StatefulWidget {
  const ResourcePage(
      {super.key,
      required this.api,
      required this.path,
      required this.title,
      required this.item,
      this.action});
  final ApiClient api;
  final String path, title;
  final Widget Function(Json, VoidCallback) item;
  final Widget? action;
  @override
  State<ResourcePage> createState() => _ResourcePageState();
}

class _ResourcePageState extends State<ResourcePage> {
  late Future<ApiPage> future;
  String? current;
  @override
  void initState() {
    super.initState();
    current = widget.path;
    load();
  }

  void load([String? path]) => setState(() {
        current = path ?? current;
        future = widget.api.page(current!);
      });
  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
            padding: const EdgeInsets.all(20),
            child: Wrap(
                spacing: 16,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(widget.title,
                      style: Theme.of(context).textTheme.headlineSmall),
                  if (widget.action != null) widget.action!,
                  IconButton(
                      tooltip: 'Atualizar',
                      onPressed: () => load(widget.path),
                      icon: const Icon(Icons.refresh))
                ])),
        Expanded(
            child: FutureBuilder<ApiPage>(
                future: future,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return ErrorPanel(error: snapshot.error!, retry: load);
                  }
                  if (!snapshot.hasData ||
                      snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final page = snapshot.data!;
                  return Column(children: [
                    Expanded(
                        child: page.items.isEmpty
                            ? const Center(
                                child: Text('Nenhum registro encontrado.'))
                            : ListView.separated(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 20, vertical: 8),
                                itemCount: page.items.length,
                                separatorBuilder: (context, index) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (_, i) =>
                                    widget.item(page.items[i], load))),
                    Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton(
                                  tooltip: 'Página anterior',
                                  onPressed: page.previous == null
                                      ? null
                                      : () => load(page.previous),
                                  icon: const Icon(Icons.chevron_left)),
                              Text('${page.count} registro(s)'),
                              IconButton(
                                  tooltip: 'Próxima página',
                                  onPressed: page.next == null
                                      ? null
                                      : () => load(page.next),
                                  icon: const Icon(Icons.chevron_right))
                            ]))
                  ]);
                }))
      ]);
}

class AppShell extends StatelessWidget {
  const AppShell(
      {super.key,
      required this.title,
      required this.subtitle,
      required this.items,
      required this.selected,
      required this.onSelect,
      required this.body,
      required this.actions});
  final String title, subtitle;
  final List<(IconData, String)> items;
  final int selected;
  final ValueChanged<int> onSelect;
  final Widget body;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    Widget navigation() => ListView(children: [
          Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.content_cut,
                        color: context.brandColors.gold, size: 30),
                    const SizedBox(height: 12),
                    Text(title, style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 6),
                    Text(subtitle)
                  ])),
          for (final (i, item) in items.indexed)
            Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                child: ListTile(
                    selected: selected == i,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    leading: Icon(item.$1),
                    title: Text(item.$2),
                    onTap: () {
                      onSelect(i);
                      if (!wide) Navigator.pop(context);
                    }))
        ]);
    return Scaffold(
        appBar: AppBar(
            title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
            actions: actions),
        drawer: wide ? null : Drawer(child: SafeArea(child: navigation())),
        body: Row(children: [
          if (wide)
            SizedBox(
                width: 245,
                child: Material(
                    color: context.brandColors.sidebar, child: navigation())),
          Expanded(child: body)
        ]));
  }
}

class LabeledField extends StatelessWidget {
  const LabeledField(this.controller, this.label,
      {super.key,
      this.validator,
      this.type,
      this.obscure = false,
      this.maxLength});
  final TextEditingController controller;
  final String label;
  final String? Function(String?)? validator;
  final TextInputType? type;
  final bool obscure;
  final int? maxLength;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
          controller: controller,
          decoration: InputDecoration(labelText: label),
          keyboardType: type,
          obscureText: obscure,
          autocorrect: !obscure,
          enableSuggestions: !obscure,
          maxLength: maxLength,
          validator: validator ??
              (v) => v == null || v.trim().isEmpty ? 'Informe $label.' : null));
}
