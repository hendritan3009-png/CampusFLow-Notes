import { useState } from "react";
import { Home, BarChart2, User, Plus } from "lucide-react";
import HomeTab, { type Task, type Course } from "./components/HomeTab";
import AnalisaTab from "./components/AnalisaTab";
import ProfileTab from "./components/ProfileTab";

type Tab = "home" | "analisa" | "profile";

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

const INITIAL_COURSES: Course[] = [
  { id: "1", name: "Bahasa Inggris Akademik" },
  { id: "2", name: "Algoritma & Pemrograman" },
  { id: "3", name: "Basis Data" },
];

const INITIAL_TASKS: Task[] = [
  {
    id: "1",
    title: "Resume Chapter 5 — Academic Writing",
    course: "Bahasa Inggris Akademik",
    deadline: new Date(Date.now() + 2 * 24 * 60 * 60 * 1000).toISOString().slice(0, 16),
    priority: "tinggi",
    done: false,
  },
  {
    id: "2",
    title: "Implementasi Sorting Algorithm",
    course: "Algoritma & Pemrograman",
    deadline: new Date(Date.now() + 5 * 24 * 60 * 60 * 1000).toISOString().slice(0, 16),
    priority: "sedang",
    done: false,
  },
  {
    id: "3",
    title: "ERD Diagram Sistem Perpustakaan",
    course: "Basis Data",
    deadline: new Date(Date.now() + 10 * 24 * 60 * 60 * 1000).toISOString().slice(0, 16),
    priority: "rendah",
    done: false,
  },
  {
    id: "4",
    title: "UTS Essay Draft",
    course: "Bahasa Inggris Akademik",
    deadline: new Date(Date.now() - 1 * 24 * 60 * 60 * 1000).toISOString().slice(0, 16),
    priority: "tinggi",
    done: true,
  },
];

export default function App() {
  const [tab, setTab] = useState<Tab>("home");
  const [tasks, setTasks] = useState<Task[]>(INITIAL_TASKS);
  const [courses, setCourses] = useState<Course[]>(INITIAL_COURSES);
  const [showAddModal, setShowAddModal] = useState(false);
  const [profile, setProfile] = useState<Profile>({
    name: "Hendri",
    nim: "2303311097",
    email: "2303311097@students.satyaterrabhinneka.ac.id",
    fakultas: "",
    jurusan: "",
    kampus: "",
  });
  const [settings, setSettings] = useState<Settings>({ voiceReminder: true, smartDeadline: false });

  function addTask(data: Omit<Task, "id" | "done">) {
    setTasks(ts => [...ts, { ...data, id: Date.now().toString(), done: false }]);
  }
  function editTask(updated: Task) {
    setTasks(ts => ts.map(t => t.id === updated.id ? updated : t));
  }
  function toggleTask(id: string) {
    setTasks(ts => ts.map(t => t.id === id ? { ...t, done: !t.done } : t));
  }
  function deleteTask(id: string) {
    setTasks(ts => ts.filter(t => t.id !== id));
  }

  function addCourse(name: string) {
    setCourses(cs => [...cs, { id: Date.now().toString(), name }]);
  }
  function deleteCourse(id: string) {
    setCourses(cs => cs.filter(c => c.id !== id));
  }
  function toggleSetting(key: keyof Settings) {
    setSettings(s => ({ ...s, [key]: !s[key] }));
  }

  const TAB_TITLES: Record<Tab, { title: string; subtitle: string }> = {
    home: { title: "CampusFlow Notes", subtitle: "Dashboard tugas mahasiswa" },
    analisa: { title: "Analisa deadline", subtitle: "Rekomendasi prioritas otomatis" },
    profile: { title: "Profil", subtitle: "Pengaturan akun & data mahasiswa" },
  };

  return (
    <div
      className="size-full flex flex-col bg-background"
      style={{ fontFamily: "'Plus Jakarta Sans', sans-serif", maxWidth: 480, margin: "0 auto" }}
    >
      {/* Header */}
      <div className="flex items-center gap-3 px-5 pt-5 pb-4 bg-background border-b border-border sticky top-0 z-30">
        <div className="w-10 h-10 rounded-2xl bg-primary flex items-center justify-center flex-shrink-0">
          <svg width="20" height="20" viewBox="0 0 24 24" fill="none">
            <rect x="3" y="3" width="18" height="18" rx="4" fill="white" fillOpacity=".2" />
            <path d="M7 9h10M7 13h7M7 17h5" stroke="white" strokeWidth="2" strokeLinecap="round" />
          </svg>
        </div>
        <div>
          <h1 style={{ fontSize: "16px", fontWeight: 700, lineHeight: 1.2 }} className="text-foreground">
            {TAB_TITLES[tab].title}
          </h1>
          <p style={{ fontSize: "12px" }} className="text-muted-foreground">{TAB_TITLES[tab].subtitle}</p>
        </div>
      </div>

      {/* Content */}
      <div className="flex-1 relative overflow-hidden">
        <div className="h-full overflow-y-auto px-4 pt-4 scrollbar-hide">
          {tab === "home" && (
            <HomeTab
              tasks={tasks}
              courses={courses}
              onToggle={toggleTask}
              onDelete={deleteTask}
              onAdd={addTask}
              onEdit={editTask}
              showModal={showAddModal}
              setShowModal={setShowAddModal}
            />
          )}
          {tab === "analisa" && <AnalisaTab tasks={tasks} />}
          {tab === "profile" && (
            <ProfileTab
              profile={profile}
              courses={courses}
              settings={settings}
              onUpdateProfile={setProfile}
              onAddCourse={addCourse}
              onDeleteCourse={deleteCourse}
              onToggleSetting={toggleSetting}
            />
          )}
        </div>

        {/* FAB — absolute within the content area so it works in any preview */}
        {tab === "home" && (
          <button
            onClick={() => setShowAddModal(true)}
            className="absolute bottom-4 right-4 w-14 h-14 rounded-2xl bg-primary text-white flex items-center justify-center active:scale-95 transition-transform"
            style={{ boxShadow: "0 8px 24px rgba(79,70,229,0.35)" }}
          >
            <Plus size={24} />
          </button>
        )}
      </div>

      {/* Bottom nav */}
      <nav className="flex items-center bg-white border-t border-border px-2 pb-safe sticky bottom-0 z-30">
        {([
          { key: "home", icon: <Home size={20} />, label: "Home" },
          { key: "analisa", icon: <BarChart2 size={20} />, label: "Analisa" },
          { key: "profile", icon: <User size={20} />, label: "Profil" },
        ] as { key: Tab; icon: React.ReactNode; label: string }[]).map(item => (
          <button
            key={item.key}
            onClick={() => setTab(item.key)}
            className={`flex-1 flex flex-col items-center gap-1 py-3 transition-colors ${
              tab === item.key ? "text-primary" : "text-muted-foreground"
            }`}
          >
            <div className={`p-2 rounded-xl transition-colors ${tab === item.key ? "bg-secondary" : ""}`}>
              {item.icon}
            </div>
            <span style={{ fontSize: "11px", fontWeight: tab === item.key ? 600 : 400 }}>{item.label}</span>
          </button>
        ))}
      </nav>
    </div>
  );
}
