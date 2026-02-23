import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:chat_bot/models/models.dart';

class AuthRepository {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Get current user
  User? get currentUser => _auth.currentUser;

  // Stream of User?
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  // Sign in with email and password
  Future<UserCredential> signInWithEmailAndPassword(
    String email,
    String password,
  ) async {
    try {
      final userCredential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      
      // Update last login time
      await _updateUserLastLogin(userCredential.user!.uid);
      
      return userCredential;
    } catch (e) {
      rethrow;
    }
  }

  // Sign up with email and password
  Future<UserCredential> signUpWithEmailAndPassword(
    String email,
    String password, {
    String? displayName,
  }) async {
    try {
      // Create user with email and password
      final userCredential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      // Update display name if provided
      if (displayName != null) {
        await userCredential.user?.updateDisplayName(displayName);
      }

      // Create user document in Firestore
      await createUserDocument(userCredential.user!, displayName: displayName);
      
      return userCredential;
    } catch (e) {
      rethrow;
    }
  }

  // Sign out
  Future<void> signOut() async {
    await _auth.signOut();
  }

  // Create or update user document in Firestore
  Future<void> createUserDocument(User user, {String? displayName}) async {
    try {
      final userModel = UserModel.fromFirebaseUser(
        user.uid,
        user.email ?? '', // Handle null email
        displayName: displayName ?? user.displayName,
        photoUrl: user.photoURL,
      );

      await _firestore
          .collection('users')
          .doc(user.uid)
          .set(userModel.toJson(), SetOptions(merge: true));
      print('User document created successfully for ${user.uid}');
    } catch (e) {
      // Log error for debugging - consider using a proper logger in production
      // ignore: avoid_print
      print('Error creating user document: $e');
      rethrow;
    }
  }

  // Update user's last login time
  Future<void> _updateUserLastLogin(String uid) async {
    await _firestore.collection('users').doc(uid).update({
      'lastLoginAt': DateTime.now().toIso8601String(),
    });
  }

  // Get user data from Firestore
  Future<UserModel?> getUserData(String uid) async {
    try {
      final doc = await _firestore.collection('users').doc(uid).get();
      if (doc.exists) {
        final data = doc.data()!;
        data['uid'] = doc.id;
        return UserModel.fromJson(data);
      }
      return null;
    } catch (e) {
      rethrow;
    }
  }

  // Stream of UserModel
  Stream<UserModel?> userData(String uid) {
    return _firestore
        .collection('users')
        .doc(uid)
        .snapshots()
        .map((doc) {
          if (doc.exists) {
            final data = doc.data()!;
            data['uid'] = doc.id;
            return UserModel.fromJson(data);
          }
          return null;
        });
  }
}
