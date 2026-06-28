import { useState } from "react";
import {
  User, Mail, LogOut, Cloud, CloudUpload, GraduationCap, BookOpen,
  Plus, Trash2, Pencil, Music, Bell, Zap, ChevronRight, X, Check
} from "lucide-react";
import type { Course } from "./HomeTab";

type Profile = {
  name: string;
  nim: string;
  email: string;
  fakultas: string;
  jurusan: string;
  kampus: string;
};

type Settings = {
  voiceReminder: boolean;
  smartDeadline: boolean;
};

type Props = {
  profile: Profile;
  courses: Course[];
  settings: Settings;
  onUpdateProfile: (p: Profile) => void;
  onAddCourse: (name: string) => void;
  onDeleteCourse: (id: string) => void;
  onToggleSetting: (key: keyof Settings) => void;
};

export default function ProfileTab({
  profile, courses, settings,
  onUpdateProfile, onAddCourse, onDeleteCourse, onToggleSetting
}: Props) {
  const [showEditProfile, setShowEditProfile] = useState(false);
  const [showAddCourse, setShowAddCourse] = useState(false);
  const [newCourse, setNewCourse] = useState("");

  const initials = profile.name.slice(0, 2).toUpperCase();

  return (
    <div className="flex flex-col gap-4 pb-24">
      {/* Profile card */}
      <div className="bg-white rounded-2xl border border-border shadow-sm p-4">
        <div className="flex items-center gap-3">
          <div className="w-16 h-16 rounded-2xl bg-gradient-to-br from-indigo-400 to-violet-500 flex items-center justify-center flex-shrink-0">
            <span style={{ fontSize: "22px", fontWeight: 700 }} className="text-white">{initials}</span>
          </div>
          <div className="flex-1 min-w-0">
            <p style={{ fontSize: "17px", fontWeight: 700 }} className="text-foreground">{profile.name}</p>
            <p style={{ fontSize: "13px" }} className="text-muted-foreground">NIM {profile.nim}</p>
          </div>
          <button
            onClick={() => setShowEditProfile(true)}
            className="w-9 h-9 rounded-xl bg-muted flex items-center justify-center"
          >
            <Pencil size={15} className="text-muted-foreground" />
          </button>
        </div>
      </div>

      {/* Google account */}
      <div className="bg-white rounded-2xl border border-border shadow-sm p-4 flex flex-col gap-3">
        <div className="flex items-center gap-3">
          <div className="w-9 h-9 rounded-xl bg-blue-50 flex items-center justify-center">
            <Mail size={16} className="text-blue-500" />
          </div>
          <div className="flex-1 min-w-0">
            <p style={{ fontSize: "13px", fontWeight: 600 }} className="text-foreground">Google terhubung</p>
            <p style={{ fontSize: "12px" }} className="text-muted-foreground truncate">{profile.email}</p>
          </div>
        </div>
        <button className="flex items-center gap-2 px-4 py-2.5 rounded-xl border border-border text-muted-foreground hover:bg-muted transition-colors w-fit"
          style={{ fontSize: "13px", fontWeight: 500 }}>
          <LogOut size={14} />
          Keluar dari Google
        </button>
      </div>

      {/* Backup */}
      <div className="bg-white rounded-2xl border border-border shadow-sm p-4 flex flex-col gap-3">
        <div className="flex items-center gap-3">
          <div className="w-9 h-9 rounded-xl bg-green-50 flex items-center justify-center">
            <Cloud size={16} className="text-green-500" />
          </div>
          <div className="flex-1">
            <p style={{ fontSize: "13px", fontWeight: 600 }} className="text-foreground">Backup tersimpan</p>
            <p style={{ fontSize: "12px" }} className="text-muted-foreground">Terakhir backup 15/06/2026 19:19.</p>
          </div>
        </div>
        <button className="flex items-center gap-2 px-4 py-3 rounded-xl bg-primary text-white w-fit transition-opacity hover:opacity-90"
          style={{ fontSize: "13px", fontWeight: 600 }}>
          <CloudUpload size={15} />
          Backup sekarang
        </button>
      </div>

      {/* Student data */}
      <div className="bg-white rounded-2xl border border-border shadow-sm p-4">
        <p style={{ fontSize: "13px", fontWeight: 700 }} className="text-foreground mb-3">Data Mahasiswa</p>
        <div className="flex flex-col gap-0">
          {[
            { icon: <User size={14} />, label: "Nama", value: profile.name },
            { icon: <GraduationCap size={14} />, label: "NIM", value: profile.nim },
            { icon: <GraduationCap size={14} />, label: "Fakultas", value: profile.fakultas || "Belum diisi" },
            { icon: <BookOpen size={14} />, label: "Jurusan", value: profile.jurusan || "Belum diisi" },
            { icon: <GraduationCap size={14} />, label: "Kampus", value: profile.kampus || "Belum diisi" },
          ].map((row, i, arr) => (
            <div
              key={row.label}
              className={`flex items-center gap-3 py-2.5 ${i < arr.length - 1 ? "border-b border-border" : ""}`}
            >
              <span className="text-muted-foreground">{row.icon}</span>
              <span style={{ fontSize: "13px" }} className="text-muted-foreground flex-1">{row.label}</span>
              <span
                style={{ fontSize: "13px", fontWeight: 600 }}
                className={row.value.startsWith("Belum") ? "text-muted-foreground" : "text-foreground"}
              >
                {row.value}
              </span>
            </div>
          ))}
        </div>
      </div>

      {/* Courses */}
      <div className="bg-white rounded-2xl border border-border shadow-sm p-4">
        <div className="flex items-center justify-between mb-3">
          <p style={{ fontSize: "13px", fontWeight: 700 }} className="text-foreground">Mata Kuliah</p>
          <button
            onClick={() => setShowAddCourse(true)}
            className="w-8 h-8 rounded-xl bg-primary flex items-center justify-center"
          >
            <Plus size={14} className="text-white" />
          </button>
        </div>
        {courses.length === 0 ? (
          <p style={{ fontSize: "13px" }} className="text-muted-foreground">Belum ada mata kuliah.</p>
        ) : (
          <div className="flex flex-col gap-2">
            {courses.map(c => (
              <div key={c.id} className="flex items-center gap-3 p-3 bg-muted rounded-xl">
                <BookOpen size={14} className="text-primary flex-shrink-0" />
                <span style={{ fontSize: "13px", fontWeight: 500 }} className="text-foreground flex-1 truncate">{c.name}</span>
                <button onClick={() => onDeleteCourse(c.id)} className="p-1 hover:text-red-500 text-muted-foreground transition-colors">
                  <Trash2 size={13} />
                </button>
              </div>
            ))}
          </div>
        )}
      </div>

      {/* Settings */}
      <div className="bg-white rounded-2xl border border-border shadow-sm p-4">
        <p style={{ fontSize: "13px", fontWeight: 700 }} className="text-foreground mb-3">Pengaturan</p>
        <div className="flex flex-col gap-0">
          <SettingRow
            icon={<Music size={14} className="text-violet-500" />}
            title="Suara Notifikasi"
            subtitle="Suara bawaan sistem aktif"
            action={<ChevronRight size={15} className="text-muted-foreground" />}
          />
          <ToggleRow
            icon={<User size={14} className="text-indigo-500" />}
            title="Voice Reminder"
            subtitle="Teks to speech menyala, sound notifikasi tetap aktif."
            checked={settings.voiceReminder}
            onToggle={() => onToggleSetting("voiceReminder")}
          />
          <ToggleRow
            icon={<Zap size={14} className="text-amber-500" />}
            title="Smart Deadline Reminder"
            subtitle="Notifikasi otomatis dijadwalkan saat deadline mendekat."
            checked={settings.smartDeadline}
            onToggle={() => onToggleSetting("smartDeadline")}
            last
          />
        </div>
      </div>

      {/* Edit profile modal */}
      {showEditProfile && (
        <EditProfileModal
          profile={profile}
          onClose={() => setShowEditProfile(false)}
          onSave={p => { onUpdateProfile(p); setShowEditProfile(false); }}
        />
      )}

      {/* Add course modal */}
      {showAddCourse && (
        <div className="fixed inset-0 z-50 flex items-end justify-center">
          <div className="absolute inset-0 bg-black/40 backdrop-blur-sm" onClick={() => setShowAddCourse(false)} />
          <div className="relative w-full bg-white rounded-t-3xl p-6 shadow-2xl max-w-lg">
            <div className="flex items-center justify-between mb-5">
              <h2 style={{ fontSize: "17px", fontWeight: 700 }} className="text-foreground">Tambah Mata Kuliah</h2>
              <button onClick={() => setShowAddCourse(false)} className="w-8 h-8 rounded-xl bg-muted flex items-center justify-center">
                <X size={16} className="text-muted-foreground" />
              </button>
            </div>
            <input
              value={newCourse}
              onChange={e => setNewCourse(e.target.value)}
              placeholder="Nama mata kuliah"
              className="w-full px-4 py-3 rounded-xl bg-muted border border-border focus:outline-none focus:ring-2 focus:ring-primary/30 text-foreground mb-4"
              style={{ fontSize: "14px" }}
              autoFocus
            />
            <button
              onClick={() => {
                if (newCourse.trim()) {
                  onAddCourse(newCourse.trim());
                  setNewCourse("");
                  setShowAddCourse(false);
                }
              }}
              className="w-full py-3.5 rounded-2xl bg-primary text-white"
              style={{ fontSize: "15px", fontWeight: 600 }}
            >
              Tambah
            </button>
          </div>
        </div>
      )}
    </div>
  );
}

function SettingRow({ icon, title, subtitle, action }: {
  icon: React.ReactNode; title: string; subtitle: string; action: React.ReactNode;
}) {
  return (
    <div className="flex items-center gap-3 py-3 border-b border-border">
      <div className="w-8 h-8 rounded-xl bg-muted flex items-center justify-center flex-shrink-0">{icon}</div>
      <div className="flex-1 min-w-0">
        <p style={{ fontSize: "13px", fontWeight: 600 }} className="text-foreground">{title}</p>
        <p style={{ fontSize: "12px" }} className="text-muted-foreground">{subtitle}</p>
      </div>
      {action}
    </div>
  );
}

function ToggleRow({ icon, title, subtitle, checked, onToggle, last }: {
  icon: React.ReactNode; title: string; subtitle: string;
  checked: boolean; onToggle: () => void; last?: boolean;
}) {
  return (
    <div className={`flex items-center gap-3 py-3 ${!last ? "border-b border-border" : ""}`}>
      <div className="w-8 h-8 rounded-xl bg-muted flex items-center justify-center flex-shrink-0">{icon}</div>
      <div className="flex-1 min-w-0">
        <p style={{ fontSize: "13px", fontWeight: 600 }} className="text-foreground">{title}</p>
        <p style={{ fontSize: "12px" }} className="text-muted-foreground">{subtitle}</p>
      </div>
      <button
        onClick={onToggle}
        className={`relative w-11 h-6 rounded-full transition-colors flex-shrink-0 ${checked ? "bg-primary" : "bg-border"}`}
        style={{ border: "2px solid transparent" }}
      >
        <span
          className={`absolute top-0.5 w-4 h-4 rounded-full bg-white shadow transition-transform ${checked ? "translate-x-5" : "translate-x-0.5"}`}
        />
      </button>
    </div>
  );
}

function EditProfileModal({ profile, onClose, onSave }: {
  profile: Profile; onClose: () => void; onSave: (p: Profile) => void;
}) {
  const [form, setForm] = useState({ ...profile });
  const set = (k: keyof Profile) => (e: React.ChangeEvent<HTMLInputElement>) =>
    setForm(f => ({ ...f, [k]: e.target.value }));

  return (
    <div className="fixed inset-0 z-50 flex items-end justify-center">
      <div className="absolute inset-0 bg-black/40 backdrop-blur-sm" onClick={onClose} />
      <div className="relative w-full bg-white rounded-t-3xl p-6 shadow-2xl max-w-lg">
        <div className="flex items-center justify-between mb-5">
          <h2 style={{ fontSize: "17px", fontWeight: 700 }} className="text-foreground">Edit Profil</h2>
          <button onClick={onClose} className="w-8 h-8 rounded-xl bg-muted flex items-center justify-center">
            <X size={16} className="text-muted-foreground" />
          </button>
        </div>
        <div className="flex flex-col gap-3 mb-5">
          {([
            ["Nama", "name"],
            ["NIM", "nim"],
            ["Email", "email"],
            ["Fakultas", "fakultas"],
            ["Jurusan", "jurusan"],
            ["Kampus", "kampus"],
          ] as [string, keyof Profile][]).map(([label, key]) => (
            <div key={key}>
              <p style={{ fontSize: "11px", fontWeight: 600, textTransform: "uppercase", letterSpacing: "0.06em" }} className="text-muted-foreground mb-1">{label}</p>
              <input
                value={form[key]}
                onChange={set(key)}
                className="w-full px-4 py-3 rounded-xl bg-muted border border-border focus:outline-none focus:ring-2 focus:ring-primary/30 text-foreground"
                style={{ fontSize: "14px" }}
              />
            </div>
          ))}
        </div>
        <button
          onClick={() => onSave(form)}
          className="w-full py-3.5 rounded-2xl bg-primary text-white"
          style={{ fontSize: "15px", fontWeight: 600 }}
        >
          Simpan
        </button>
      </div>
    </div>
  );
}
