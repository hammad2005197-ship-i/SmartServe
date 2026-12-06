import 'dart:io';

import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../core/theme.dart';
import '../../navigation/app_router.dart';
import '../../repositories/repositories.dart';
import '../../widgets/common.dart';
import '../../widgets/loading_button.dart';
import 'location_picker_screen.dart';
import 'order_detail_screen.dart';

/// Booking: requirements, images, address, date, time, map location -> submit.
class BookOrderScreen extends StatefulWidget {
  final int providerId;
  final String providerName;
  final String category;
  const BookOrderScreen({super.key, required this.providerId, required this.providerName, required this.category});
  @override
  State<BookOrderScreen> createState() => _BookOrderScreenState();
}

class _BookOrderScreenState extends State<BookOrderScreen> {
  final _form = GlobalKey<FormState>();
  final _req = TextEditingController();
  final _address = TextEditingController();
  final List<XFile> _images = [];
  DateTime? _date;
  TimeOfDay? _time;
  LatLng? _location;

  Future<void> _pickImages() async {
    final picked = await ImagePicker().pickMultiImage(imageQuality: 70, maxWidth: 1600);
    if (picked.isEmpty) return;
    setState(() {
      _images.addAll(picked);
      if (_images.length > 5) _images.removeRange(5, _images.length);
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, firstDate: now, lastDate: now.add(const Duration(days: 90)), initialDate: _date ?? now);
    if (d != null) setState(() => _date = d);
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: _time ?? const TimeOfDay(hour: 10, minute: 0));
    if (t != null) setState(() => _time = t);
  }

  Future<void> _pickLocation() async {
    final ll = await push<LatLng>(context, LocationPickerScreen(initial: _location));
    if (ll != null) setState(() => _location = ll);
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_date == null) throw Exception('Please select a booking date');
    if (_time == null) throw Exception('Please select a booking time');
    final r = await OrderRepository.create(
      fields: {
        'providerId': '${widget.providerId}',
        'requirements': _req.text.trim(),
        'address': _address.text.trim(),
        'bookingDate': DateFormat('yyyy-MM-dd').format(_date!),
        'bookingTime': '${_time!.hour.toString().padLeft(2, '0')}:${_time!.minute.toString().padLeft(2, '0')}',
        if (_location != null) 'latitude': '${_location!.latitude}',
        if (_location != null) 'longitude': '${_location!.longitude}',
      },
      images: _images.map((x) => x.path).toList(),
    );
    if (!mounted) return;
    final id = (r['order'] as Map)['Id'] as int;
    showSuccess(context, 'Order submitted! ${widget.providerName} has been notified.');
    Navigator.of(context).pushReplacement(fadeRoute(OrderDetailScreen(orderId: id)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Book service')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          AppCard(
            child: Row(children: [
              const Icon(Icons.engineering_outlined, color: AppColors.blue, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(widget.providerName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  Text(widget.category, style: const TextStyle(color: AppColors.blue)),
                ]),
              ),
            ]),
          ),
          const SectionTitle('Service requirements'),
          AppTextField(
            controller: _req,
            label: 'Describe the work needed',
            hint: 'e.g. Kitchen sink leaking, need pipe replacement',
            maxLines: 4,
            validator: (v) => (v ?? '').trim().length < 10 ? 'Please describe the work (at least 10 characters)' : null,
          ),
          Row(children: [
            const Text('Photos (optional, up to 5)', style: TextStyle(fontWeight: FontWeight.w600)),
            const Spacer(),
            TextButton.icon(onPressed: _images.length >= 5 ? null : _pickImages, icon: const Icon(Icons.add_photo_alternate_outlined), label: const Text('Add')),
          ]),
          if (_images.isNotEmpty)
            SizedBox(
              height: 86,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _images.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) => Stack(children: [
                  ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.file(File(_images[i].path), width: 86, height: 86, fit: BoxFit.cover)),
                  Positioned(
                    right: 0,
                    top: 0,
                    child: InkWell(
                      onTap: () => setState(() => _images.removeAt(i)),
                      child: const CircleAvatar(radius: 12, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 14, color: Colors.white)),
                    ),
                  ),
                ]),
              ),
            ),
          const SectionTitle('Where & when'),
          AppTextField(controller: _address, label: 'Service address', icon: Icons.home_outlined, maxLines: 2, validator: (v) => (v ?? '').trim().length < 5 ? 'Enter the full address' : null),
          AppCard(
            onTap: _pickLocation,
            child: Row(children: [
              Icon(_location == null ? Icons.add_location_alt_outlined : Icons.location_on, color: AppColors.blue),
              const SizedBox(width: 12),
              Expanded(
                child: Text(_location == null
                    ? 'Share location on Google Maps (optional)'
                    : 'Location shared: ${_location!.latitude.toStringAsFixed(5)}, ${_location!.longitude.toStringAsFixed(5)}'),
              ),
              const Icon(Icons.chevron_right),
            ]),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: AppCard(
                onTap: _pickDate,
                child: Row(children: [
                  const Icon(Icons.event_outlined, color: AppColors.blue),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_date == null ? 'Select date' : DateFormat('EEE, d MMM').format(_date!))),
                ]),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppCard(
                onTap: _pickTime,
                child: Row(children: [
                  const Icon(Icons.schedule_outlined, color: AppColors.blue),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_time == null ? 'Select time' : _time!.format(context))),
                ]),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          const Text('Your exact location is shared only with this provider, and only after they accept your order.',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
          const SizedBox(height: 20),
          LoadingButton(label: 'Submit order', icon: Icons.send_rounded, loadingText: 'Submitting...', onPressed: _submit),
          const SizedBox(height: 24),
        ]),
      ),
    );
  }
}
