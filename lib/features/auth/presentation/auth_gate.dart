import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'sign_in_screen.dart';
import 'auth_providers.dart';
import '../../home/presentation/home_screen.dart';

class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateChangesProvider);
    final userDataAsync = ref.watch(userDataProvider);

    return authState.when(
      data: (user) {
        if (user == null) {
          return const SignInScreen();
        }

        return userDataAsync.when(
          data: (userModel) {
            // If user is signed in but doesn't have a document yet, create one
            if (userModel == null) {
              final authRepo = ref.read(authRepositoryProvider);
              // Create user document
              authRepo.createUserDocument(user);
              // Return loading while document is being created
              return const Scaffold(
                body: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 16),
                      Text('Setting up your profile...'),
                    ],
                  ),
                ),
              );
            }
            
            // Show Home Screen as the front page after sign-in
            return const HomeScreen();
          },
          loading: () => const Scaffold(
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Loading...'),
                ],
              ),
            ),
          ),
          error: (error, stack) => Scaffold(
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text('Error loading user data'),
                  Text('Error: ${error.toString()}'),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: () {
                      ref.refresh(userDataProvider).when(
                        data: (_) {
                          // Refresh completed successfully
                        },
                        loading: () {
                          // Refresh started
                        },
                        error: (error, stack) {
                          // Refresh failed - user will see retry option
                        },
                      );
                    },
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
      loading: () => const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      ),
      error: (error, stack) => Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('Error checking authentication status'),
              Text('Auth Error: ${error.toString()}'),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => ref.refresh(authStateChangesProvider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
