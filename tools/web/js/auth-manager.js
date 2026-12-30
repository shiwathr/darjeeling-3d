// Firebase Auth & Role-Based Access Control (RBAC) Manager for DARJEELING 3D
// Connects to existing Firebase project (triple-element-86t0w / darjeeling-3d-db).
// Never stores or exposes administrator credentials; all permissions are enforced by Firestore Rules.

import { initializeApp } from 'https://www.gstatic.com/firebasejs/11.1.0/firebase-app.js';
import {
  getAuth,
  onAuthStateChanged,
  signInWithEmailAndPassword,
  createUserWithEmailAndPassword,
  signInWithPopup,
  GoogleAuthProvider,
  sendPasswordResetEmail,
  sendEmailVerification,
  updateProfile,
  signOut,
  reload,
} from 'https://www.gstatic.com/firebasejs/11.1.0/firebase-auth.js';
import {
  getFirestore,
  doc,
  getDoc,
  setDoc,
  updateDoc,
  deleteDoc,
  collection,
  getDocs,
  query,
  orderBy,
  limit,
  serverTimestamp,
} from 'https://www.gstatic.com/firebasejs/11.1.0/firebase-firestore.js';

// Public Firebase Web App config (matches firebase-applet-config.json)
const FIREBASE_CONFIG = {
  apiKey: 'AIzaSyCGgG-gFi7Bwypx9EEjnyzpr76xu7u-MNk',
  authDomain: 'triple-element-86t0w.firebaseapp.com',
  projectId: 'triple-element-86t0w',
  storageBucket: 'triple-element-86t0w.firebasestorage.app',
  messagingSenderId: '931005182467',
  appId: '1:931005182467:web:92cc0c09c0c3b0fa231436',
};

const app = initializeApp(FIREBASE_CONFIG);
const auth = getAuth(app);
const db = getFirestore(app, 'darjeeling-3d-db');
const googleProvider = new GoogleAuthProvider();

export class AuthManager {
  constructor() {
    this.user = null;
    this.role = 'PLAYER';
    this.allowedLayers = [];
    this.listeners = new Set();

    onAuthStateChanged(auth, async (u) => {
      this.user = u;
      if (u) {
        await this.refreshRole();
      } else {
        this.role = 'PLAYER';
        this.allowedLayers = [];
      }
      this.emit();
    });
  }

  onChange(fn) {
    this.listeners.add(fn);
    return () => this.listeners.delete(fn);
  }

  emit() {
    const state = this.getState();
    for (const fn of this.listeners) {
      try { fn(state); } catch (err) { console.error('[AuthManager listener]', err); }
    }
  }

  getState() {
    return {
      user: this.user,
      authenticated: Boolean(this.user),
      emailVerified: Boolean(this.user?.emailVerified),
      role: this.role,
      allowedLayers: this.allowedLayers,
      displayName: this.user?.displayName || this.user?.email?.split('@')[0] || 'Explorer',
      email: this.user?.email || '',
      uid: this.user?.uid || '',
    };
  }

  async refreshRole() {
    if (!this.user) {
      this.role = 'PLAYER';
      this.allowedLayers = [];
      return;
    }
    try {
      const ref = doc(db, 'user_roles', this.user.uid);
      const snap = await getDoc(ref);
      if (snap.exists()) {
        const d = snap.data();
        const r = String(d.role || 'PLAYER').toUpperCase();
        this.role = ['OWNER', 'ADMIN', 'PLAYER'].includes(r) ? r : 'PLAYER';
        this.allowedLayers = Array.isArray(d.allowedLayers) ? d.allowedLayers : [];
      } else {
        // Bootstrap default PLAYER record (backend rules enforce that non-owners cannot self-assign OWNER/ADMIN)
        this.role = 'PLAYER';
        this.allowedLayers = [];
        if (this.user.emailVerified) {
          await setDoc(ref, {
            uid: this.user.uid,
            email: this.user.email || '',
            displayName: this.user.displayName || this.user.email?.split('@')[0] || 'Explorer',
            role: 'PLAYER',
            allowedLayers: [],
            updatedAt: serverTimestamp(),
          }).catch(() => {});
          // If backend elevated this verified account to OWNER, re-read
          const check = await getDoc(ref).catch(() => null);
          if (check?.exists()) {
            const d = check.data();
            this.role = String(d.role || 'PLAYER').toUpperCase();
          }
        }
      }
    } catch (err) {
      console.warn('[AuthManager] Role lookup fallback to PLAYER:', err?.message);
      this.role = 'PLAYER';
      this.allowedLayers = [];
    }
    // Check if Firestore rules grant owner-level access via users_private or user_roles
    if (this.user.emailVerified && this.role === 'PLAYER') {
      try {
        const ownerProbe = await getDoc(doc(db, 'system_settings', 'platform'));
        if (ownerProbe.exists() && ownerProbe.data()?.ownerUid === this.user.uid) {
          this.role = 'OWNER';
        }
      } catch (_) {}
    }
  }

  async loginWithEmail(email, password) {
    const cred = await signInWithEmailAndPassword(auth, email.trim(), password);
    this.user = cred.user;
    await this.refreshRole();
    this.emit();
    return this.getState();
  }

  async registerWithEmail(email, password, displayName) {
    const cred = await createUserWithEmailAndPassword(auth, email.trim(), password);
    if (displayName && displayName.trim()) {
      await updateProfile(cred.user, { displayName: displayName.trim() });
    }
    await sendEmailVerification(cred.user);
    this.user = cred.user;
    await this.refreshRole();
    this.emit();
    return this.getState();
  }

  async loginWithGoogle() {
    const cred = await signInWithPopup(auth, googleProvider);
    this.user = cred.user;
    await this.refreshRole();
    this.emit();
    return this.getState();
  }

  async sendPasswordReset(email) {
    await sendPasswordResetEmail(auth, email.trim());
  }

  async resendVerification() {
    if (!this.user) throw new Error('Not signed in');
    await sendEmailVerification(this.user);
  }

  async reloadUser() {
    if (!this.user) return null;
    await reload(this.user);
    this.user = auth.currentUser;
    await this.refreshRole();
    this.emit();
    return this.getState();
  }

  async logout() {
    await signOut(auth);
    this.user = null;
    this.role = 'PLAYER';
    this.allowedLayers = [];
    this.emit();
  }

  // --- Backend-enforced Firestore Operations ---

  async logActivity(action, target, details = '') {
    if (!this.user || !this.user.emailVerified) return;
    const logId = `log_${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 6)}`;
    try {
      await setDoc(doc(db, 'audit_logs', logId), {
        id: logId,
        actorUid: this.user.uid,
        actorEmail: this.user.email || '',
        actorRole: this.role,
        action: String(action).slice(0, 64),
        target: String(target).slice(0, 120),
        details: String(details).slice(0, 400),
        createdAt: serverTimestamp(),
      });
    } catch (_) {
      // Silently ignore if caller lacks permission
    }
  }

  async saveGISLayer(serializedLayer) {
    if (!this.user) throw new Error('Authentication required');
    const ref = doc(db, 'gis_layers', serializedLayer.id);
    await setDoc(ref, {
      ...serializedLayer,
      ownerUid: this.user.uid,
      updatedByUid: this.user.uid,
      updatedAt: serverTimestamp(),
    });
    await this.logActivity('GIS_LAYER_SAVE', serializedLayer.name, `v${serializedLayer.version} (${serializedLayer.format})`);
  }

  async deleteGISLayer(layerId, layerName = '') {
    if (!this.user) throw new Error('Authentication required');
    await deleteDoc(doc(db, 'gis_layers', layerId));
    await this.logActivity('GIS_LAYER_DELETE', layerName || layerId);
  }

  async listGISLayers() {
    const q = query(collection(db, 'gis_layers'), limit(50));
    const snap = await getDocs(q);
    return snap.docs.map((d) => d.data());
  }

  async listUsers() {
    const q = query(collection(db, 'user_roles'), limit(100));
    const snap = await getDocs(q);
    return snap.docs.map((d) => d.data());
  }

  async assignUserRole(targetUid, role, allowedLayers = []) {
    if (!this.user) throw new Error('Authentication required');
    await updateDoc(doc(db, 'user_roles', targetUid), {
      role,
      allowedLayers,
      updatedAt: serverTimestamp(),
    });
    await this.logActivity('USER_ROLE_UPDATE', targetUid, `role=${role}, layers=${allowedLayers.length}`);
  }

  async listAuditLogs() {
    const q = query(collection(db, 'audit_logs'), orderBy('createdAt', 'desc'), limit(40));
    const snap = await getDocs(q);
    return snap.docs.map((d) => d.data());
  }

  async saveBuildingOverride(building) {
    if (!this.user) throw new Error('Authentication required');
    const id = building.id || `bldg_${Date.now().toString(36)}`;
    await setDoc(doc(db, 'world_buildings', id), {
      id,
      name: String(building.name || 'Darjeeling Structure').slice(0, 80),
      category: String(building.category || 'commercial').slice(0, 32),
      floors: Math.min(10, Math.max(1, Math.round(Number(building.floors || 2)))),
      width_m: Math.min(28, Math.max(4, Number(building.width_m || 10))),
      depth_m: Math.min(28, Math.max(4, Number(building.depth_m || 10))),
      roof_style: building.roof_style === 'flat_terrace' ? 'flat_terrace' : 'pitched',
      color_idx: Math.min(5, Math.max(0, Math.round(Number(building.color_idx || 0)))),
      x: Number(building.x || 0),
      y: Number(building.y || 0),
      z: Number(building.z || 0),
      yaw_deg: Number(building.yaw_deg || 0),
      source: 'user_authored_edit',
      authorUid: this.user.uid,
      updatedAt: serverTimestamp(),
    });
    await this.logActivity('BUILDING_SAVE', building.name || id, `floors=${building.floors}`);
  }

  async loadSystemSettings() {
    try {
      const snap = await getDoc(doc(db, 'system_settings', 'platform'));
      return snap.exists() ? snap.data() : null;
    } catch (_) {
      return null;
    }
  }

  async saveSystemSettings(settings) {
    if (!this.user) throw new Error('Authentication required');
    await setDoc(doc(db, 'system_settings', 'platform'), {
      ...settings,
      ownerUid: this.user.uid,
      updatedAt: serverTimestamp(),
    });
    await this.logActivity('SYSTEM_SETTINGS_UPDATE', 'platform', JSON.stringify(settings).slice(0, 200));
  }
}
