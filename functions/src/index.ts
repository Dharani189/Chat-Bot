/**
 * Import function triggers from their respective submodules:
 *
 * import {onCall} from "firebase-functions/v2/https";
 * import {onDocumentWritten} from "firebase-functions/v2/firestore";
 *
 * See a full list of supported triggers at https://firebase.google.com/docs/functions
 */

import {setGlobalOptions} from "firebase-functions";
import {onSchedule} from "firebase-functions/v2/scheduler";
import {onDocumentCreated} from "firebase-functions/v2/firestore";
import * as admin from "firebase-admin";

admin.initializeApp();

// Start writing functions
// https://firebase.google.com/docs/functions/typescript

// For cost control, you can set the maximum number of containers that can be
// running at the same time. This helps mitigate the impact of unexpected
// traffic spikes by instead downgrading performance. This limit is a
// per-function limit. You can override the limit for each function using the
// `maxInstances` option in the function's options, e.g.
// `onRequest({ maxInstances: 5 }, (req, res) => { ... })`.
// NOTE: setGlobalOptions does not apply to functions using the v1 API. V1
// functions should each use functions.runWith({ maxInstances: 10 }) instead.
// In the v1 API, each function can only serve one request per container, so
// this will be the maximum concurrent request count.
setGlobalOptions({maxInstances: 10});

// export const helloWorld = onRequest((request, response) => {
//   logger.info("Hello logs!", {structuredData: true});
//   response.send("Hello from Firebase!");
// });

export const sendChatNotification = onDocumentCreated(
  "chats/{chatId}/messages/{messageId}",
  async (event) => {
    const snap = event.data;
    if (!snap) {
      console.log("No message data found.");
      return;
    }

    const message = snap.data();
    const chatId = event.params?.chatId;
    const senderId = message?.senderId;

    // Get the chat document to find participants and their names
    const chatDoc = await admin
      .firestore()
      .collection("chats")
      .doc(chatId)
      .get();
    const chatData = chatDoc.data();
    if (!chatData) {
      console.log("Chat document not found.");
      return;
    }

    const participants = chatData.participants;
    if (!participants || !Array.isArray(participants)) {
      console.log("Participants field is missing or not an array.");
      return;
    }

    // Find the recipient (the other participant besides the sender)
    const recipientId = participants.find((id: string) => id !== senderId);
    if (!recipientId) {
      console.log("Recipient not found.");
      return;
    }

    // Get recipient's device token
    const userDoc = await admin
      .firestore()
      .collection("users")
      .doc(recipientId)
      .get();
    const userData = userDoc.data();
    if (!userData || !userData.fcmToken) {
      console.log("Recipient FCM token not found for user:", recipientId);
      return;
    }
    const fcmToken = userData.fcmToken;

    // Get sender's name from the chat document
    const senderName = (chatData.participantNames || {})[senderId] || "Someone";

    // Prepare notification payload
    const payload: admin.messaging.Message = {
      notification: {
        title: `New message from ${senderName}`,
        body: message.text || "You have a new message",
      },
      data: {chatId: chatId},
      token: fcmToken,
    };

    // Send FCM notification
    try {
      await admin.messaging().send(payload);
      console.log("Notification sent successfully to", recipientId);
    } catch (err: unknown) {
      console.error("Error sending notification:", err);
      // Optional: Clean up invalid tokens when the error has a string `code`
      if (
        err &&
        typeof (err as any).code === "string" &&
        ((err as any).code === "messaging/invalid-registration-token" ||
          (err as any).code ===
            "messaging/registration-token-not-registered")
      ) {
        // Remove the invalid token from the user's document
        await userDoc.ref.update({
          fcmToken: admin.firestore.FieldValue.delete(),
        });
      }
    }
  },
);

// Runs every minute to deliver due reminders via FCM
export const deliverDueReminders = onSchedule("* * * * *", async () => {
  const now = admin.firestore.Timestamp.now();
  const db = admin.firestore();

  // Find reminders due now (<= now) and not delivered
  const snap = await db
    .collection("reminders")
    .where("delivered", "==", false)
    .where("scheduledAt", "<=", now)
    .limit(100)
    .get();

  const messages: Array<Promise<unknown>> = [];

  for (const doc of snap.docs) {
    const data = doc.data();
    const userId = data.userId as string | undefined;
    const title = (data.title as string) || "Reminder";
    if (!userId) continue;

    // Lookup FCM token
    const uDoc = await db.collection("users").doc(userId).get();
    const user = uDoc.data();
    const token = (user?.fcmToken as string | undefined) || undefined;
    if (!token) {
      // Still mark delivered to avoid repeated attempts without token
      await doc.ref.update({delivered: true});
      continue;
    }

    const payload: admin.messaging.Message = {
      notification: {
        title: "Reminder",
        body: title,
      },
      data: {type: "reminder", reminderId: doc.id},
      token,
    };

    messages.push(
      admin
        .messaging()
        .send(payload)
        .then(async () => {
          await doc.ref.update({
            delivered: true,
            deliveredAt: admin.firestore.FieldValue.serverTimestamp(),
          });
        })
        .catch(async (e) => {
          console.error("Failed to send reminder", doc.id, e);
          const code = (e && (e as any).code) as string | undefined;
          if (
            code === "messaging/invalid-registration-token" ||
            code === "messaging/registration-token-not-registered"
          ) {
            await uDoc.ref.update({
              fcmToken: admin.firestore.FieldValue.delete(),
            });
          }
        })
    );
  }

  await Promise.all(messages);
});
