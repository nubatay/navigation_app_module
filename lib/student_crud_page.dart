import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class StudentCrudPage extends StatefulWidget {
  const StudentCrudPage({super.key});

  @override
  State<StudentCrudPage> createState() => _StudentCrudPageState();
}

class _StudentCrudPageState extends State<StudentCrudPage> {
  final nameController = TextEditingController();
  final courseController = TextEditingController();

  late final String uid;
  late final CollectionReference<Map<String, dynamic>> students;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> studentStream;

  bool saving = false;
  String? editingId;

  @override
  void initState() {
    super.initState();

    // AuthGate guarantees a signed-in, non-anonymous user.
    // Path: users/{signedInUid}/students
    final user = FirebaseAuth.instance.currentUser!;
    uid = user.uid;

    students = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('students');

    studentStream = students.orderBy('name').snapshots();
  }

  @override
  void dispose() {
    nameController.dispose();
    courseController.dispose();
    super.dispose();
  }

  void showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> openForm({DocumentSnapshot<Map<String, dynamic>>? doc}) async {
    if (saving) return;

    editingId = doc?.id;
    nameController.text = (doc?['name'] as String?) ?? '';
    courseController.text = (doc?['course'] as String?) ?? '';
    saving = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(editingId == null ? 'Add Student' : 'Edit Student'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameController,
                    enabled: !saving,
                    maxLength: 80,
                    decoration: const InputDecoration(labelText: 'Name'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: courseController,
                    enabled: !saving,
                    maxLength: 80,
                    decoration: const InputDecoration(labelText: 'Course'),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: saving
                      ? null
                      : () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: saving
                      ? null
                      : () => saveFromDialog(dialogContext, setDialogState),
                  child: Text(saving ? 'Saving...' : 'Save'),
                ),
              ],
            );
          },
        );
      },
    );

    editingId = null;
    nameController.clear();
    courseController.clear();
  }

  Future<void> saveFromDialog(
    BuildContext dialogContext,
    StateSetter setDialogState,
  ) async {
    // Guard against a queued tap arriving before the rebuild.
    if (saving) return;

    final name = nameController.text.trim();
    final course = courseController.text.trim();

    if (name.isEmpty || course.isEmpty) {
      showMessage('Enter both name and course.');
      return;
    }

    // Capture the id once. `CollectionReference.doc()` accepts a
    // nullable String?, so passing null would silently create a NEW
    // document instead of updating the current one.
    final id = editingId;
    final wasEdit = id != null;

    setDialogState(() => saving = true);

    try {
      if (!wasEdit) {
        await students.add({
          'name': name,
          'course': course,
        });
      } else {
        await students.doc(id).update({
          'name': name,
          'course': course,
        });
      }

      if (!dialogContext.mounted) return;
      Navigator.of(dialogContext).pop();
      showMessage(wasEdit ? 'Record updated.' : 'Record added.');
    } catch (error) {
      if (!dialogContext.mounted) return;
      setDialogState(() => saving = false);
      showMessage('Unable to save: $error');
    }
  }

  Future<void> delete(DocumentSnapshot<Map<String, dynamic>> doc) async {
    final name = (doc['name'] as String?) ?? 'this record';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete record?'),
        content: Text('Remove "$name" from your student list?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await doc.reference.delete();
      showMessage('Record deleted.');
    } catch (error) {
      showMessage('Unable to delete: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Student Records'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: saving ? null : () => openForm(),
        icon: const Icon(Icons.add),
        label: const Text('Add Student'),
      ),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: studentStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Unable to load records: ${snapshot.error}'),
              ),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final docs = snapshot.data?.docs ?? [];

          if (docs.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No student records yet.\nTap "Add Student" to create one.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            itemCount: docs.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final doc = docs[index];
              final name = (doc['name'] as String?) ?? '';
              final course = (doc['course'] as String?) ?? '';

              return ListTile(
                title: Text(name),
                subtitle: Text(course),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Edit',
                      icon: const Icon(Icons.edit),
                      onPressed: saving ? null : () => openForm(doc: doc),
                    ),
                    IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: saving ? null : () => delete(doc),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}