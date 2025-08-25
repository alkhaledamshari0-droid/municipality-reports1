import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';

Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  print("📩 رسالة في الخلفية: ${message.notification?.title}");
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();

  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  runApp(MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  void initState() {
    super.initState();
    _setupFCM();
  }

  void _setupFCM() async {
    FirebaseMessaging messaging = FirebaseMessaging.instance;

    // طلب الإذن من المستخدم (iOS)
    await messaging.requestPermission();

    // الحصول على الـ Token
    String? token = await messaging.getToken();
    print("🔥 FCM Token: $token");

    // الاستماع للإشعارات أثناء فتح التطبيق
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      print("📩 إشعار أمامي: ${message.notification?.title}");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message.notification?.title ?? "إشعار جديد")),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: "بلاغات البلدية",
      debugShowCheckedModeBanner: false,
      theme: ThemeData(primarySwatch: Colors.green),
      home: HomeScreen(),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text("الرئيسية")),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => ReportScreen()),
                  );
                },
                child: const Text("إرسال بلاغ"),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => MonitorScreen()),
                  );
                },
                child: const Text("شاشة المراقبين"),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key});

  @override
  _ReportScreenState createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  final TextEditingController _typeController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  File? _image;
  bool _loading = false;

  Future<void> _pickImage() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.camera);
    if (picked != null) {
      setState(() {
        _image = File(picked.path);
      });
    }
  }

  Future<void> _sendReport() async {
    if (_typeController.text.isEmpty ||
        _descController.text.isEmpty ||
        _image == null) {
      return;
    }

    setState(() => _loading = true);

    try {
      // رفع الصورة
      final ref = FirebaseStorage.instance.ref(
        "reports/${DateTime.now().millisecondsSinceEpoch}.jpg",
      );
      await ref.putFile(_image!);
      final url = await ref.getDownloadURL();

      // حفظ البلاغ
      final reportRef =
          await FirebaseFirestore.instance.collection("reports").add({
        "type": _typeController.text,
        "description": _descController.text,
        "image": url,
        "status": "جديد",
        "timestamp": FieldValue.serverTimestamp(),
      });

      // 🔔 إضافة إشعار بسيط في مجموعة "notifications"
      await FirebaseFirestore.instance.collection("notifications").add({
        "title": "بلاغ جديد",
        "body": "نوع: ${_typeController.text}",
        "reportId": reportRef.id,
        "timestamp": FieldValue.serverTimestamp(),
      });

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("تم إرسال البلاغ بنجاح")));
      Navigator.pop(context);
    } catch (e) {
      print(e);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("حدث خطأ أثناء الإرسال")));
    }

    setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text("إرسال بلاغ")),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: [
                    TextField(
                      controller: _typeController,
                      decoration:
                          const InputDecoration(labelText: "نوع المخالفة"),
                    ),
                    TextField(
                      controller: _descController,
                      decoration: const InputDecoration(labelText: "الوصف"),
                    ),
                    const SizedBox(height: 10),
                    _image == null
                        ? const Text("لم يتم اختيار صورة")
                        : Image.file(_image!, height: 150),
                    ElevatedButton(
                      onPressed: _pickImage,
                      child: const Text("التقاط صورة"),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: _sendReport,
                      child: const Text("إرسال البلاغ"),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class MonitorScreen extends StatelessWidget {
  const MonitorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text("شاشة المراقبين")),
        body: StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection("reports")
              .orderBy("timestamp", descending: true)
              .snapshots(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final docs = snapshot.data!.docs;
            if (docs.isEmpty) {
              return const Center(child: Text("لا توجد بلاغات حالياً"));
            }

            return ListView.builder(
              itemCount: docs.length,
              itemBuilder: (context, index) {
                final data = docs[index].data() as Map<String, dynamic>;
                return Card(
                  margin: const EdgeInsets.all(10),
                  child: ListTile(
                    leading: Image.network(
                      data["image"],
                      width: 60,
                      height: 60,
                      fit: BoxFit.cover,
                    ),
                    title: Text(data["type"] ?? "غير محدد"),
                    subtitle: Text(data["description"] ?? ""),
                    trailing: Text(data["status"] ?? "جديد"),
                    onTap: () async {
                      await FirebaseFirestore.instance
                          .collection("reports")
                          .doc(docs[index].id)
                          .update({"status": "تمت المعالجة"});
                    },
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
