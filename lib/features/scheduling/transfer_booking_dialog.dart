import 'package:flutter/material.dart';
import '../../domain/access.dart';
import '../../domain/scheduling.dart';

class TransferBookingDialog extends StatefulWidget {
  const TransferBookingDialog(
      {super.key, required this.schedule, required this.booking});
  final AuthorizedSchedule schedule;
  final Booking booking;

  @override
  State<TransferBookingDialog> createState() => _TransferBookingDialogState();
}

class _TransferBookingDialogState extends State<TransferBookingDialog> {
  Barber? selected;
  String? error;

  @override
  Widget build(BuildContext context) {
    if (!widget.schedule.user.isAdmin) {
      return AlertDialog(
          title: const Text('Acesso restrito'),
          content: const Text('Somente o admin pode transferir agendamentos.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Fechar'))
          ]);
    }
    final booking = widget.booking;
    final date =
        MaterialLocalizations.of(context).formatCompactDate(booking.start);
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
        TimeOfDay.fromDateTime(booking.start),
        alwaysUse24HourFormat: true);
    final candidates = widget.schedule.professionals
        .where((b) => b.id != booking.barber.id)
        .toList();
    return AlertDialog(
      title: const Text('Transferir agendamento'),
      content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(
                    '${booking.customer}\n${booking.service.name} • ${booking.service.minutes} min\n$date às $time',
                    style: const TextStyle(height: 1.6)),
                const SizedBox(height: 12),
                Text('Funcionário atual: ${booking.barber.name}'),
                const SizedBox(height: 20),
                const Text('Escolha o funcionário de destino:',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                for (final barber in candidates) ...[
                  Builder(builder: (context) {
                    final free = booking.status == BookingStatus.confirmed &&
                        widget.schedule
                            .available(barber, booking.service, booking.start);
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      enabled: free,
                      selected: selected == barber,
                      leading: Icon(selected == barber
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked),
                      title: Text(barber.name),
                      subtitle: Text(
                          free ? 'Disponível' : 'Indisponível neste horário'),
                      onTap: free
                          ? () => setState(() {
                                selected = barber;
                                error = null;
                              })
                          : null,
                    );
                  }),
                ],
                if (error != null)
                  Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Semantics(
                          liveRegion: true,
                          child: Text(error!,
                              style: TextStyle(
                                  color:
                                      Theme.of(context).colorScheme.error)))),
                const SizedBox(height: 12),
                const Text(
                    'A transferência mantém a data, o horário e o serviço. Nenhuma mensagem de WhatsApp será enviada nesta demonstração.',
                    style: TextStyle(fontSize: 12, height: 1.5)),
              ]))),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Voltar')),
        FilledButton(
            onPressed: selected == null
                ? null
                : () {
                    try {
                      widget.schedule.transfer(booking, selected!);
                      Navigator.pop(context, true);
                    } on StateError catch (e) {
                      setState(() {
                        error = e.message;
                        selected = null;
                      });
                    } on ArgumentError catch (e) {
                      setState(() {
                        error = e.message.toString();
                        selected = null;
                      });
                    }
                  },
            child: const Text('Confirmar transferência')),
      ],
    );
  }
}
