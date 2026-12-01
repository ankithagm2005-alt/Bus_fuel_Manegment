import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/api_client.dart';
import '../services/auth_provider.dart';
import '../theme/gmu_theme.dart';
import '../widgets/full_width_table.dart';

class UserManagementScreen extends StatefulWidget {
  const UserManagementScreen({super.key});

  @override
  State<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen> {
  List<Map<String, dynamic>> _users = [];
  bool _loading = true;
  String _errorMsg = '';
  String _successMsg = '';

  @override
  void initState() {
    super.initState();
    _fetchUsers();
  }

  Future<void> _fetchUsers() async {
    setState(() => _loading = true);
    try {
      final res = await ApiClient.get('/users');
      if (mounted) {
        setState(() => _users = (res['users'] as List?)?.cast<Map<String, dynamic>>() ?? []);
      }
    } catch (_) {
      if (mounted) setState(() => _errorMsg = 'Failed to load accounts.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openCreateDialog() async {
    final fullCtrl = TextEditingController();
    final userCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final pwCtrl = TextEditingController();
    String role = 'DRIVER';

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Provision New Account', style: TextStyle(fontFamily: 'serif', fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: fullCtrl, decoration: const InputDecoration(labelText: 'Full Legal Name', hintText: 'Ramesh Gowda')),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: userCtrl, decoration: const InputDecoration(labelText: 'Username', hintText: 'driver_rg'))),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: role,
                          decoration: const InputDecoration(labelText: 'Role Permission'),
                          items: const [
                            DropdownMenuItem(value: 'DRIVER', child: Text('DRIVER')),
                            DropdownMenuItem(value: 'ADMIN', child: Text('ADMINISTRATOR')),
                            DropdownMenuItem(value: 'PETROL_BUNK', child: Text('PETROL BUNK')),
                          ],
                          onChanged: (v) => setLocal(() => role = v ?? 'DRIVER'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Email Address', hintText: 'ramesh@gmu.ac.in')),
                  const SizedBox(height: 10),
                  TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone Number', hintText: '+91 9876543210')),
                  const SizedBox(height: 10),
                  TextField(controller: pwCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Initial Password (Min 8 chars)')),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: GmuColors.maroon, foregroundColor: Colors.white),
              child: const Text('Create Account'),
            ),
          ],
        ),
      ),
    );

    if (ok != true) return;
    setState(() {
      _errorMsg = '';
      _successMsg = '';
    });
    try {
      await ApiClient.post('/users', {
        'full_name': fullCtrl.text.trim(),
        'username': userCtrl.text.trim().toLowerCase(),
        'email': emailCtrl.text.trim().toLowerCase(),
        'phone_number': phoneCtrl.text.trim(),
        'role': role,
        'password': pwCtrl.text,
      });
      _successMsg = 'User ${userCtrl.text.trim()} created successfully.';
      await _fetchUsers();
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorMsg = e.message);
    }
  }

  Future<void> _toggleStatus(Map<String, dynamic> u) async {
    final active = u['is_active'] == true || u['is_active'] == 1;
    setState(() {
      _errorMsg = '';
      _successMsg = '';
    });
    try {
      await ApiClient.put('/users/${u['id']}/status', {'is_active': !active});
      _successMsg = 'User ${u['username']} status updated.';
      await _fetchUsers();
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorMsg = e.message);
    }
  }

  Future<void> _resetPassword(Map<String, dynamic> u) async {
    final pwCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Reset Password: ${u['username']}', style: const TextStyle(fontFamily: 'serif', fontWeight: FontWeight.bold)),
        content: TextField(
          controller: pwCtrl,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'New Password (Min 8 chars)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: GmuColors.maroon, foregroundColor: Colors.white),
            child: const Text('Reset'),
          ),
        ],
      ),
    );

    if (ok != true) return;
    if (pwCtrl.text.length < 8) {
      setState(() => _errorMsg = 'Password must be at least 8 characters long.');
      return;
    }
    try {
      await ApiClient.put('/users/${u['id']}/reset-password', {'new_password': pwCtrl.text});
      if (mounted) setState(() => _successMsg = 'Password for ${u['username']} successfully reset.');
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorMsg = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentAdminId = context.watch<AuthProvider>().user?.id;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Personnel & Role Management', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, fontFamily: 'serif', color: GmuColors.slate900)),
                SizedBox(height: 2),
                Text('Safely provision Drivers, Petrol Bunk Operators, and Fleet Administrators', style: TextStyle(fontSize: 12.5, color: GmuColors.slate500)),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton.icon(onPressed: _fetchUsers, icon: const Icon(Icons.refresh, size: 16), label: const Text('Refresh', style: TextStyle(fontSize: 12))),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: _openCreateDialog,
                  style: ElevatedButton.styleFrom(backgroundColor: GmuColors.maroon, foregroundColor: Colors.white),
                  icon: const Icon(Icons.add, size: 17, color: GmuColors.goldMuted),
                  label: const Text('Create Account', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                ),
              ],
            ),
          ],
          ),
        ),
        const SizedBox(height: 16),
        if (_errorMsg.isNotEmpty) _banner(_errorMsg, GmuColors.rose50, GmuColors.rose200, GmuColors.rose700),
        if (_successMsg.isNotEmpty) _banner(_successMsg, GmuColors.emerald50, GmuColors.emerald200, GmuColors.emerald800),

        Container(
          width: double.infinity,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: GmuColors.slate200)),
          clipBehavior: Clip.antiAlias,
          child: _loading
              ? const Padding(padding: EdgeInsets.all(36), child: Center(child: CircularProgressIndicator(color: GmuColors.maroon)))
              : FullWidthTable(
                  child: DataTable(
                    headingRowColor: WidgetStateProperty.all(GmuColors.slate50),
                    columns: const [
                      DataColumn(label: Text('FULL NAME', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                      DataColumn(label: Text('USERNAME', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                      DataColumn(label: Text('EMAIL', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                      DataColumn(label: Text('ROLE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                      DataColumn(label: Text('PHONE', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                      DataColumn(label: Text('STATUS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                      DataColumn(label: Text('ACTIONS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: GmuColors.slate600))),
                    ],
                    rows: _users.map((u) {
                      final active = u['is_active'] == true || u['is_active'] == 1;
                      final role = u['role']?.toString() ?? '';
                      final uid = int.tryParse(u['id']?.toString() ?? '0') ?? 0;
                      return DataRow(
                        cells: [
                          DataCell(Text(u['full_name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700))),
                          DataCell(Text(u['username']?.toString() ?? '', style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600))),
                          DataCell(Text(u['email']?.toString() ?? '')),
                          DataCell(Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: role == 'ADMIN' ? GmuColors.rose50 : role == 'PETROL_BUNK' ? GmuColors.amber50 : GmuColors.blue50,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: role == 'ADMIN' ? GmuColors.rose200 : role == 'PETROL_BUNK' ? GmuColors.amber200 : GmuColors.blue200),
                            ),
                            child: Text(role, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: role == 'ADMIN' ? GmuColors.maroon : role == 'PETROL_BUNK' ? GmuColors.amber800 : GmuColors.blue700)),
                          )),
                          DataCell(Text(u['phone_number']?.toString().isNotEmpty == true ? u['phone_number'].toString() : '—', style: const TextStyle(fontFamily: 'monospace'))),
                          DataCell(Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: active ? GmuColors.emerald50 : GmuColors.slate100, borderRadius: BorderRadius.circular(999)),
                            child: Text(active ? 'Active' : 'Inactive', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: active ? GmuColors.emerald700 : GmuColors.slate500)),
                          )),
                          DataCell(Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(tooltip: 'Reset Password', onPressed: () => _resetPassword(u), icon: const Icon(Icons.key_outlined, size: 17, color: GmuColors.amber600)),
                              if (uid != currentAdminId)
                                IconButton(
                                  tooltip: active ? 'Deactivate' : 'Activate',
                                  onPressed: () => _toggleStatus(u),
                                  icon: Icon(active ? Icons.toggle_on : Icons.toggle_off, size: 24, color: active ? GmuColors.emerald600 : GmuColors.slate400),
                                ),
                            ],
                          )),
                        ],
                      );
                    }).toList(),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _banner(String msg, Color bg, Color border, Color fg) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10), border: Border.all(color: border)),
      child: Text(msg, style: TextStyle(fontSize: 12.5, color: fg, fontWeight: FontWeight.w600)),
    );
  }
}
