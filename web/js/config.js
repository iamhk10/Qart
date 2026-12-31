// Firebase web app settings (Firebase console → Project settings → Your apps → Web).
// These values are public identifiers, not secrets; access is controlled by the security rules.
// On Firebase Hosting you can leave the placeholders: they are read from /__/firebase/init.json.
export const firebaseConfig = {
  apiKey: 'YOUR_API_KEY',
  authDomain: 'YOUR_PROJECT_ID.firebaseapp.com',
  projectId: 'YOUR_PROJECT_ID',
  storageBucket: 'YOUR_PROJECT_ID.firebasestorage.app',
  appId: 'YOUR_APP_ID',
};

export const FUNCTIONS_REGION = 'asia-south1';
export const FIREBASE_SDK = 'https://www.gstatic.com/firebasejs/13.5.1';
// true: talk to the local emulators when the page is opened on localhost.
export const USE_EMULATORS = false;
