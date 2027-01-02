// Firebase Auth (Google OAuth + Email/Password), Server-Enforced SUPER_OWNER RBAC,
// Persistent Object/Asset/Revision/Backup Management for DARJEELING 3D.

import { initializeApp } from 'https://www.gstatic.com/firebasejs/11.1.0/firebase-app.js';
import {
  getAuth,
  onAuthStateChanged,
  signInWithPopup,
  signInWithRedirect,
  getRedirectResult,
  GoogleAuthProvider,
  signInWithEmailAndPassword,
  sendPasswordResetEmail,
  signOut,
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
import {
  getStorage,
  ref as storageRef,
  uploadBytes,
  getDownloadURL,
} from 'https://www.gstatic.com/firebasejs/11.1.0/firebase-storage.js';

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
const storage = getStorage(app);
const googleProvider = new GoogleAuthProvider();

export class AdminBackend {
  constructor() {
    this.user = null;
    this.role = 'VIEWER'; // 'SUPER_OWNER' | 'ADMIN' | 'EDITOR' | 'VIEWER'
    this.listeners = new Set();

    getRedirectResult(auth).catch(() => {});

    onAuthStateChanged(auth, async (u) => {
      this.user = u;
      if (u) {
        await this.resolveRole();
      } else {
        this.role = 'VIEWER';
      }
      this.emit();
    });
  }

  onChange(fn) {
    this.listeners.add(fn);
    return () => this.listeners.delete(fn);
  }

  emit() {
    const st = this.getState();
    for (const fn of this.listeners) {
      try { fn(st); } catch (e) { console.error(e); }
    }
  }

  getState() {
    return {
      user: this.user,
      authenticated: Boolean(this.user),
      emailVerified: Boolean(this.user?.emailVerified),
      uid: this.user?.uid || '',
      email: this.user?.email || '',
      displayName: this.user?.displayName || this.user?.email?.split('@')[0] || 'Guest',
      role: this.role,
      isSuperOwner: this.role === 'SUPER_OWNER',
      canEdit: this.role === 'SUPER_OWNER' || this.role === 'ADMIN' || this.role === 'EDITOR',
    };
  }

  async resolveRole() {
    if (!this.user) {
      this.role = 'VIEWER';
      return;
    }
    try {
      // 1. Authoritative backend SUPER_OWNER check: only isAdmin() (verified shiwathr@gmail.com) can list user_roles
      try {
        await getDocs(query(collection(db, 'user_roles'), limit(1)));
        this.role = 'SUPER_OWNER';
        await setDoc(doc(db, 'user_roles', this.user.uid), {
          uid: this.user.uid,
          email: this.user.email || '',
          displayName: this.user.displayName || 'Shiwath',
          role: 'SUPER_OWNER',
          allowedLayers: ['*'],
          updatedAt: serverTimestamp(),
        }).catch(() => {});
        return;
      } catch (_) {}

      // 2. Otherwise read assigned role from user_roles/{uid}
      const roleDoc = await getDoc(doc(db, 'user_roles', this.user.uid));
      if (roleDoc.exists()) {
        const r = String(roleDoc.data().role || 'VIEWER').toUpperCase();
        this.role = ['SUPER_OWNER', 'ADMIN', 'EDITOR', 'VIEWER'].includes(r) ? r : 'VIEWER';
        return;
      }

      // 3. Bootstrap default VIEWER record for new verified users
      if (this.user.emailVerified) {
        await setDoc(doc(db, 'user_roles', this.user.uid), {
          uid: this.user.uid,
          email: this.user.email || '',
          displayName: this.user.displayName || 'User',
          role: 'VIEWER',
          allowedLayers: [],
          updatedAt: serverTimestamp(),
        }).catch(() => {});
      }
      this.role = 'VIEWER';
    } catch (_) {
      this.role = 'VIEWER';
    }
  }

  async loginWithGoogle() {
    try {
      const cred = await signInWithPopup(auth, googleProvider);
      this.user = cred.user;
      await this.resolveRole();
      this.emit();
      return this.getState();
    } catch (err) {
      if (err?.code === 'auth/popup-blocked' || err?.code === 'auth/operation-not-supported-in-this-environment') {
        await signInWithRedirect(auth, googleProvider);
        return this.getState();
      }
      throw err;
    }
  }

  async loginWithEmail(email, password) {
    const cred = await signInWithEmailAndPassword(auth, email.trim(), password);
    this.user = cred.user;
    await this.resolveRole();
    this.emit();
    return this.getState();
  }

  async sendPasswordReset(email) {
    await sendPasswordResetEmail(auth, email.trim());
  }

  async logout() {
    await signOut(auth);
    this.user = null;
    this.role = 'VIEWER';
    this.emit();
  }

  async logActivity(action, target, details = '') {
    if (!this.user?.emailVerified) return;
    const id = `log_${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 6)}`;
    try {
      await setDoc(doc(db, 'audit_logs', id), {
        id,
        actorUid: this.user.uid,
        actorEmail: this.user.email || '',
        actorRole: this.role,
        action: String(action).slice(0, 64),
        target: String(target).slice(0, 120),
        details: String(details).slice(0, 400),
        createdAt: serverTimestamp(),
      });
    } catch (_) {}
  }

  // --- Map Objects (CRUD + Revisions + Safe Delete) ---
  async loadObjects() {
    const snap = await getDocs(query(collection(db, 'admin_objects'), limit(300)));
    return snap.docs.map((d) => d.data());
  }

  async saveObject(obj, note = 'Update object') {
    if (!this.user) throw new Error('Authentication required');
    const nextVer = Number(obj.version || 0) + 1;
    const nowIso = new Date().toISOString();
    const payload = {
      id: obj.id,
      name: String(obj.name || 'Unnamed Object').slice(0, 100),
      category: String(obj.category || 'buildings').slice(0, 32),
      layer: String(obj.layer || obj.category || 'buildings').slice(0, 32),
      lat: Number(obj.lat || 27.041),
      lon: Number(obj.lon || 88.2663),
      elevationM: Number(obj.elevationM || 2042),
      x: Number(obj.x || 0),
      y: Number(obj.y || 0),
      z: Number(obj.z || 0),
      rotX: Number(obj.rotX || 0),
      rotY: Number(obj.rotY || 0),
      rotZ: Number(obj.rotZ || 0),
      scaleX: Number(obj.scaleX || 1),
      scaleY: Number(obj.scaleY || 1),
      scaleZ: Number(obj.scaleZ || 1),
      dimensionsJson: JSON.stringify(obj.dimensions || {}),
      archJson: JSON.stringify(obj.arch || {}),
      assetRef: String(obj.assetRef || ''),
      groupId: String(obj.groupId || ''),
      status: ['draft', 'published', 'deleted'].includes(obj.status) ? obj.status : 'draft',
      version: nextVer,
      createdAt: obj.createdAt || nowIso,
      updatedAtIso: nowIso,
      updatedByUid: this.user.uid,
      updatedAt: serverTimestamp(),
    };

    await setDoc(doc(db, 'admin_objects', obj.id), payload);

    // Record revision snapshot
    const revId = `rev_${obj.id}_v${nextVer}_${Date.now().toString(36)}`;
    await setDoc(doc(db, 'admin_revisions', revId), {
      id: revId,
      objectId: obj.id,
      objectName: payload.name,
      version: nextVer,
      note: String(note).slice(0, 160),
      snapshotJson: JSON.stringify(payload).slice(0, 120000),
      actorUid: this.user.uid,
      actorEmail: this.user.email || '',
      createdAt: serverTimestamp(),
    }).catch(() => {});

    await this.logActivity('OBJECT_SAVE', payload.name, `v${nextVer} [${payload.status}] ${note}`);
    return { ...obj, version: nextVer, createdAt: payload.createdAt, updatedAtIso: nowIso };
  }

  async listRevisions(objectId = null) {
    const snap = await getDocs(query(collection(db, 'admin_revisions'), orderBy('createdAt', 'desc'), limit(60)));
    const rows = snap.docs.map((d) => d.data());
    return objectId ? rows.filter((r) => r.objectId === objectId) : rows;
  }

  // --- 3D Asset Library (Firebase Storage + Firestore Metadata) ---
  async uploadModelAsset(file, meta = {}) {
    if (!this.user) throw new Error('Authentication required');
    const id = meta.id || `asset_${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 6)}`;
    const ext = (file.name.split('.').pop() || '').toLowerCase();
    let downloadUrl = '';
    let storagePath = `admin_models/${id}/${file.name}`;

    try {
      const ref = storageRef(storage, storagePath);
      await uploadBytes(ref, file);
      downloadUrl = await getDownloadURL(ref);
    } catch (err) {
      // Fallback: local ObjectURL when Storage rules/quota block binary upload, still persisting metadata
      downloadUrl = URL.createObjectURL(file);
      storagePath = `local://${file.name}`;
    }

    const version = Number(meta.version || 1);
    const assetDoc = {
      id,
      name: meta.name || file.name.replace(/\.[^/.]+$/, ''),
      filename: file.name,
      format: ext,
      sizeBytes: file.size,
      storagePath,
      downloadUrl,
      visible: true,
      version,
      historyJson: JSON.stringify([...(meta.history || []), { version, filename: file.name, uploadedAt: new Date().toISOString() }]),
      ownerUid: this.user.uid,
      updatedAt: serverTimestamp(),
    };
    await setDoc(doc(db, 'admin_assets', id), assetDoc);
    await this.logActivity('ASSET_UPLOAD', file.name, `format=${ext}, v${version}`);
    return assetDoc;
  }

  async listAssets() {
    const snap = await getDocs(query(collection(db, 'admin_assets'), limit(100)));
    return snap.docs.map((d) => d.data());
  }

  // --- Layers, Users, Backups & Settings ---
  async saveLayer(layer) {
    if (!this.user) throw new Error('Authentication required');
    await setDoc(doc(db, 'admin_layers', layer.id), {
      ...layer,
      updatedByUid: this.user.uid,
      updatedAt: serverTimestamp(),
    });
  }

  async loadLayers() {
    const snap = await getDocs(query(collection(db, 'admin_layers'), limit(50)));
    return snap.docs.map((d) => d.data());
  }

  async listUsers() {
    const snap = await getDocs(query(collection(db, 'user_roles'), limit(100)));
    return snap.docs.map((d) => d.data());
  }

  async setUserRole(targetUid, role) {
    if (!this.user) throw new Error('Authentication required');
    await updateDoc(doc(db, 'user_roles', targetUid), {
      role,
      updatedAt: serverTimestamp(),
    });
    await this.logActivity('USER_ROLE_CHANGE', targetUid, `role=${role}`);
  }

  async createBackup(objects, layers, assets) {
    if (!this.user) throw new Error('Authentication required');
    const id = `bkp_${Date.now().toString(36)}`;
    const json = JSON.stringify({ exportedAt: new Date().toISOString(), objects, layers, assets });
    await setDoc(doc(db, 'admin_backups', id), {
      id,
      objectCount: objects.length,
      layerCount: layers.length,
      assetCount: assets.length,
      payloadJson: json.slice(0, 450000),
      ownerUid: this.user.uid,
      createdAt: serverTimestamp(),
    });
    await this.logActivity('DB_BACKUP', id, `${objects.length} objects`);
    return { id, json };
  }

  async listAuditLogs() {
    const snap = await getDocs(query(collection(db, 'audit_logs'), orderBy('createdAt', 'desc'), limit(60)));
    return snap.docs.map((d) => d.data());
  }

  async savePlatformSettings(settings) {
    if (!this.user) throw new Error('Authentication required');
    await setDoc(doc(db, 'platform_settings', 'studio'), {
      ...settings,
      ownerUid: this.user.uid,
      updatedAt: serverTimestamp(),
    });
    await this.logActivity('SETTINGS_SAVE', 'studio', JSON.stringify(settings));
  }

  async loadPlatformSettings() {
    try {
      const s = await getDoc(doc(db, 'platform_settings', 'studio'));
      return s.exists() ? s.data() : null;
    } catch (_) {
      return null;
    }
  }
}
