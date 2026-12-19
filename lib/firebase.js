/**
 * WORKTIME — Firebase NoSQL (Firestore) Adapter & Configuration
 * Provides document collection mappings and helper interfaces for Firebase Firestore.
 */

import fs from 'node:fs';
import path from 'node:path';

// Firebase Collections Registry for WORKTIME
export const FIRESTORE_COLLECTIONS = {
  DEPARTMENTS: 'departments',
  EMPLOYEES: 'employees',
  WIFI_NETWORKS: 'wifi_networks',
  USERS: 'users',
  ATTENDANCE: 'attendance',
  ATTENDANCE_LOGS: 'attendance_logs',
  WORKING_SETTINGS: 'working_settings'
};

/**
 * Initializes and returns the Firestore instance if firebase-admin is installed
 * and service account credentials are provided.
 */
export async function getFirestoreDb() {
  const serviceAccountPath = process.env.FIREBASE_SERVICE_ACCOUNT_PATH;
  const projectId = process.env.FIREBASE_PROJECT_ID || 'worktime-corp';

  try {
    const { initializeApp, cert, getApps } = await import('firebase-admin/app');
    const { getFirestore } = await import('firebase-admin/firestore');

    if (!getApps().length) {
      if (serviceAccountPath && fs.existsSync(path.resolve(serviceAccountPath))) {
        const serviceAccount = JSON.parse(fs.readFileSync(path.resolve(serviceAccountPath), 'utf8'));
        initializeApp({
          credential: cert(serviceAccount),
          projectId
        });
      } else {
        // Fallback for emulator or Google Cloud default credentials
        initializeApp({ projectId });
      }
    }

    return getFirestore();
  } catch (err) {
    console.warn('[Firebase] Firebase Admin SDK is not loaded or configured. Using local NoSQL store.');
    return null;
  }
}

export default {
  FIRESTORE_COLLECTIONS,
  getFirestoreDb
};
