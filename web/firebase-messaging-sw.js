/* eslint-disable no-undef */
// Firebase Messaging service worker for Flutter Web
// Uses compat builds per Firebase guidance for service workers

importScripts('https://www.gstatic.com/firebasejs/9.22.0/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/9.22.0/firebase-messaging-compat.js');

// Your Firebase config must match your web app config
const firebaseConfig = {
  apiKey: "AIzaSyAyhJl-bvnjHiWQac0M52whjBgY2zyawxA",
  authDomain: "chat-app-ef9a0.firebaseapp.com",
  projectId: "chat-app-ef9a0",
  storageBucket: "chat-app-ef9a0.firebasestorage.app",
  messagingSenderId: "655350336703",
  appId: "1:655350336703:web:2076a100dfacf6f88aca0a"
};

firebase.initializeApp(firebaseConfig);
const messaging = firebase.messaging();

// Background message handler
messaging.onBackgroundMessage((payload) => {
  // Customize notification here
  const notificationTitle = payload.notification?.title || 'New message';
  const notificationOptions = {
    body: payload.notification?.body || '',
    icon: '/icons/Icon-192.png',
    data: payload.data || {},
  };

  self.registration.showNotification(notificationTitle, notificationOptions);
});

// Optional: handle notification clicks
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const target = event.notification?.data?.link || '/';
  event.waitUntil(self.clients.openWindow(target));
});
