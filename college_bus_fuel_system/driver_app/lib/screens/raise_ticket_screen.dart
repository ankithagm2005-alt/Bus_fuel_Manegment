import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import '../services/fuel_service.dart';
import '../models/bus_model.dart';

class RaiseTicketScreen extends StatefulWidget {
  final BusModel bus;

  const RaiseTicketScreen({Key? key, required this.bus}) : super(key: key);

  @override
  State<RaiseTicketScreen> createState() => _RaiseTicketScreenState();
}

class _RaiseTicketScreenState extends State<RaiseTicketScreen> {
  final _formKey = GlobalKey<FormState>();

  final _litresController = TextEditingController();
  final _reasonController = TextEditingController(text: 'Institutional campus route schedule');
  final _odometerController = TextEditingController();

  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _odometerController.text = widget.bus.currentOdometer.toStringAsFixed(0);
  }

  @override
  void dispose() {
    _litresController.dispose();
    _reasonController.dispose();
    _odometerController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) return;

    final auth = Provider.of<AuthService>(context, listen: false);
    if (auth.token == null) return;

    setState(() => _isSubmitting = true);

    try {
      final litres = double.parse(_litresController.text.trim());
      final odo = double.parse(_odometerController.text.trim());
      final reason = _reasonController.text.trim();

      final res = await FuelService.raiseFuelTicket(
        busId: widget.bus.id,
        fuelType: widget.bus.fuelType,
        requestedLitres: litres,
        reason: reason,
        odometerReading: odo,
        token: auth.token!,
      );

      final msg = res['message'] ?? 'Fuel ticket raised successfully.';

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: Colors.green,
            duration: const Duration(seconds: 4),
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Raise Fuel Ticket'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Vehicle Summary Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF6FF),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.directions_bus, color: Color(0xFF2563EB), size: 28),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.bus.busNumber,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                          Text(
                            'Reg: ${widget.bus.registrationNumber} | Fuel: ${widget.bus.fuelType}',
                            style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Tank Capacity: ${widget.bus.fuelTankCapacity.toStringAsFixed(0)} L | Odo: ${widget.bus.currentOdometer.toStringAsFixed(0)} km',
                            style: const TextStyle(fontSize: 11, color: Color(0xFF475569), fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Form fields card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pre-Authorization Request',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A)),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'All fuel requests must be reviewed and approved by the Administrator prior to visiting the petrol station.',
                      style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                    ),
                    const Divider(height: 24),

                    // Requested Litres
                    TextFormField(
                      controller: _litresController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'Requested Fuel Quantity (Litres)',
                        suffixText: 'L',
                        prefixIcon: const Icon(Icons.local_gas_station, size: 20),
                        border: const OutlineInputBorder(),
                        helperText: 'Max allowable: ${widget.bus.fuelTankCapacity.toStringAsFixed(0)} Litres',
                      ),
                      validator: (val) {
                        final n = double.tryParse(val ?? '');
                        if (n == null || n <= 0) return 'Enter a valid quantity greater than 0';
                        if (n > widget.bus.fuelTankCapacity) {
                          return 'Exceeds fuel tank capacity of ${widget.bus.fuelTankCapacity.toStringAsFixed(0)}L';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Current Odometer
                    TextFormField(
                      controller: _odometerController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Current Odometer Reading (km)',
                        suffixText: 'km',
                        prefixIcon: Icon(Icons.speed, size: 20),
                        border: OutlineInputBorder(),
                      ),
                      validator: (val) {
                        final n = double.tryParse(val ?? '');
                        if (n == null || n < 0) return 'Enter a valid odometer reading';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Reason / Trip
                    TextFormField(
                      controller: _reasonController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Purpose / Route Justification',
                        prefixIcon: Icon(Icons.description, size: 20),
                        border: OutlineInputBorder(),
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) {
                          return 'Please describe the route or purpose for this fuel request';
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Submit Button
              ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _handleSubmit,
                icon: _isSubmitting
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.send_rounded, size: 18),
                label: Text(
                  _isSubmitting ? 'Submitting Request...' : 'Submit Fuel Request to Admin',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
