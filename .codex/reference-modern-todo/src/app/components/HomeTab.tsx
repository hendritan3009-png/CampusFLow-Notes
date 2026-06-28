import { useState } from "react";
import {
  ClipboardList, CheckCircle2, Calendar, CalendarDays,
  Zap, Filter, ChevronDown, Plus, Trash2, Pencil, BookOpen, X, Check
} from "lucide-react";

export type Task = {
  id: string;
  title: string;
  course: string;
  deadline: string;
  priority: "tinggi" | "sedang" | "rendah";
  done: boolean;
};

export type Course = { id: string; name: string };

const MONTHS = [
  "Januari", "Februari", "Maret", "April", "Mei", "Juni",
  "Juli", "Agustus", "September", "Oktober", "November", "Desember"
];

const PRIORITY_COLORS: Record<Task["priority"], string> = {
  tinggi: "bg-red-50 text-red-600 border-red-200",
  sedang: "bg-amber-50 text-amber-600 border-amber-200",
  rendah: "bg-green-50 text-green-600 border-green-200",
};

const PRIORITY_LABELS: Record<Task["priority"], string> = {
  tinggi: "Tinggi",
  sedang: "Sedang",
  rendah: "Rendah",
};

type Props = {
  tasks: Task[];
  courses: Course[];
  onToggle: (id: string) => void;
  onDelete: (id: string) => void;
  onAdd: (task: Omit<Task, "id" | "done">) => void;
  onEdit: (task: Task) => void;
  showModal: boolean;
  setShowModal: (v: boolean) => void;
};

export default function HomeTab({ tasks, courses, onToggle, onDelete, onAdd, onEdit, showModal, setShowModal }: Props) {
  const [tab, setTab] = useState<"semua" | "belum" | "selesai">("semua");
  const [filterCourse, setFilterCourse] = useState("semua");
  const [filterMonth, setFilterMonth] = useState("semua");
  const [showFilter, setShowFilter] = useState(false);
  const [editingTask, setEditingTask] = useState<Task | null>(null);

  const active = tasks.filter(t => !t.done).length;
  const done = tasks.filter(t => t.done).length;
  const today = tasks.filter(t => {
    const d = new Date(t.deadline);
    const now = new Date();
    return !t.done && d.toDateString() === now.toDateString();
  }).length;
  const thisWeek = tasks.filter(t => {
    const d = new Date(t.deadline);
    const now = new Date();
    const weekMs = 7 * 24 * 60 * 60 * 1000;
    return !t.done && d.getTime() - now.getTime() <= weekMs && d.getTime() >= now.getTime();
  }).length;

  const nearest = tasks
    .filter(t => !t.done)
    .sort((a, b) => new Date(a.deadline).getTime() - new Date(b.deadline).getTime())[0];

  const filtered = tasks.filter(t => {
    if (tab === "belum" && t.done) return false;
    if (tab === "selesai" && !t.done) return false;
    if (filterCourse !== "semua" && t.course !== filterCourse) return false;
    if (filterMonth !== "semua") {
      const d = new Date(t.deadline);
      if (d.getMonth() !== parseInt(filterMonth)) return false;
    }
    return true;
  });

  const sortLabel =
    filtered.length === 0 ? "Deadline terdekat" :
    filtered[0]
      ? new Date(filtered.sort((a, b) => new Date(a.deadline).getTime() - new Date(b.deadline).getTime())[0].deadline)
          .toLocaleDateString("id-ID", { day: "numeric", month: "short" })
      : "";

  function formatDeadline(iso: string) {
    return new Date(iso).toLocaleDateString("id-ID", { weekday: "short", day: "numeric", month: "short", year: "numeric" });
  }

  function openEdit(task: Task) {
    setEditingTask(task);
    setShowModal(true);
  }

  return (
    <div className="flex flex-col gap-4 pb-24">
      {/* Stats */}
      <div className="grid grid-cols-2 gap-3">
        <StatCard icon={<ClipboardList size={20} className="text-indigo-500" />} label="Tugas aktif" value={active} />
        <StatCard icon={<CheckCircle2 size={20} className="text-emerald-500" />} label="Selesai" value={done} />
        <StatCard icon={<Calendar size={20} className="text-violet-500" />} label="Hari ini" value={today} />
        <StatCard icon={<CalendarDays size={20} className="text-sky-500" />} label="Minggu ini" value={thisWeek} />
      </div>

      {/* Deadline banner */}
      <div className="rounded-2xl bg-gradient-to-r from-indigo-500 to-violet-500 p-4 flex items-center gap-3">
        <div className="w-9 h-9 rounded-xl bg-white/20 flex items-center justify-center flex-shrink-0">
          <Zap size={18} className="text-white" />
        </div>
        <div>
          <p className="text-white/70" style={{ fontSize: "11px", fontWeight: 500, textTransform: "uppercase", letterSpacing: "0.06em" }}>Deadline terdekat</p>
          {nearest ? (
            <p className="text-white" style={{ fontSize: "14px", fontWeight: 600 }}>
              {nearest.title} — {formatDeadline(nearest.deadline)}
            </p>
          ) : (
            <p className="text-white" style={{ fontSize: "14px", fontWeight: 600 }}>Belum ada deadline aktif</p>
          )}
        </div>
      </div>

      {/* Tab filter */}
      <div className="flex bg-white rounded-2xl p-1 gap-1 shadow-sm border border-border">
        {(["semua", "belum", "selesai"] as const).map(t => (
          <button
            key={t}
            onClick={() => setTab(t)}
            className={`flex-1 py-2 rounded-xl transition-all ${tab === t ? "bg-primary text-white shadow-sm" : "text-muted-foreground"}`}
            style={{ fontSize: "13px", fontWeight: 500 }}
          >
            {t === "semua" ? "Semua" : t === "belum" ? "Belum selesai" : "Selesai"}
          </button>
        ))}
      </div>

      {/* Filter panel toggle */}
      <button
        onClick={() => setShowFilter(v => !v)}
        className="flex items-center gap-2 px-4 py-3 bg-white rounded-2xl border border-border shadow-sm w-full text-left"
      >
        <Filter size={15} className="text-primary" />
        <span style={{ fontSize: "13px", fontWeight: 600 }} className="text-foreground flex-1">Filter tugas</span>
        <ChevronDown
          size={15}
          className={`text-muted-foreground transition-transform ${showFilter ? "rotate-180" : ""}`}
        />
      </button>

      {showFilter && (
        <div className="bg-white rounded-2xl border border-border shadow-sm p-4 flex flex-col gap-3 -mt-2">
          <FilterSelect
            label="Mata kuliah"
            icon={<BookOpen size={14} className="text-muted-foreground" />}
            value={filterCourse}
            onChange={setFilterCourse}
            options={[
              { value: "semua", label: "Semua mata kuliah" },
              ...courses.map(c => ({ value: c.name, label: c.name }))
            ]}
          />
          <FilterSelect
            label="Bulan"
            icon={<Calendar size={14} className="text-muted-foreground" />}
            value={filterMonth}
            onChange={setFilterMonth}
            options={[
              { value: "semua", label: "Semua bulan" },
              ...MONTHS.map((m, i) => ({ value: String(i), label: m }))
            ]}
          />
        </div>
      )}

      {/* Task list header */}
      <div className="flex items-center justify-between">
        <span style={{ fontSize: "15px", fontWeight: 700 }} className="text-foreground">
          Daftar tugas ({filtered.length})
        </span>
        <span style={{ fontSize: "12px" }} className="text-muted-foreground">{sortLabel}</span>
      </div>

      {/* Tasks */}
      {filtered.length === 0 ? (
        <div className="bg-white rounded-2xl border border-border p-8 text-center">
          <div className="w-12 h-12 rounded-full bg-muted mx-auto mb-3 flex items-center justify-center">
            <ClipboardList size={22} className="text-muted-foreground" />
          </div>
          <p style={{ fontSize: "14px" }} className="text-muted-foreground">Tidak ada tugas ditemukan</p>
        </div>
      ) : (
        <div className="flex flex-col gap-2">
          {filtered
            .sort((a, b) => new Date(a.deadline).getTime() - new Date(b.deadline).getTime())
            .map(task => (
            <TaskCard
              key={task.id}
              task={task}
              onToggle={() => onToggle(task.id)}
              onDelete={() => onDelete(task.id)}
              onEdit={() => openEdit(task)}
              formatDeadline={formatDeadline}
            />
          ))}
        </div>
      )}

      {showModal && (
        <TaskModal
          courses={courses}
          editingTask={editingTask}
          onClose={() => { setShowModal(false); setEditingTask(null); }}
          onSave={(data) => {
            if (editingTask) {
              onEdit({ ...editingTask, ...data });
            } else {
              onAdd(data);
            }
            setShowModal(false);
            setEditingTask(null);
          }}
        />
      )}
    </div>
  );
}

function StatCard({ icon, label, value }: { icon: React.ReactNode; label: string; value: number }) {
  return (
    <div className="bg-white rounded-2xl p-4 border border-border shadow-sm flex flex-col gap-2">
      <div className="w-9 h-9 rounded-xl bg-muted flex items-center justify-center">{icon}</div>
      <div>
        <p style={{ fontSize: "24px", fontWeight: 700, lineHeight: 1.1 }} className="text-foreground">{value}</p>
        <p style={{ fontSize: "12px" }} className="text-muted-foreground mt-0.5">{label}</p>
      </div>
    </div>
  );
}

function FilterSelect({
  label, icon, value, onChange, options
}: {
  label: string;
  icon: React.ReactNode;
  value: string;
  onChange: (v: string) => void;
  options: { value: string; label: string }[];
}) {
  return (
    <div className="flex flex-col gap-1">
      <span style={{ fontSize: "11px", fontWeight: 600, textTransform: "uppercase", letterSpacing: "0.06em" }} className="text-muted-foreground">{label}</span>
      <div className="relative">
        <div className="absolute left-3 top-1/2 -translate-y-1/2 pointer-events-none">{icon}</div>
        <select
          value={value}
          onChange={e => onChange(e.target.value)}
          className="w-full pl-8 pr-8 py-2.5 bg-muted rounded-xl border border-border appearance-none text-foreground"
          style={{ fontSize: "13px", fontWeight: 500 }}
        >
          {options.map(o => <option key={o.value} value={o.value}>{o.label}</option>)}
        </select>
        <ChevronDown size={14} className="absolute right-3 top-1/2 -translate-y-1/2 pointer-events-none text-muted-foreground" />
      </div>
    </div>
  );
}

function TaskCard({
  task, onToggle, onDelete, onEdit, formatDeadline
}: {
  task: Task;
  onToggle: () => void;
  onDelete: () => void;
  onEdit: () => void;
  formatDeadline: (s: string) => string;
}) {
  const isOverdue = !task.done && new Date(task.deadline) < new Date();

  return (
    <div className={`bg-white rounded-2xl border border-border shadow-sm p-4 flex gap-3 items-start transition-opacity ${task.done ? "opacity-60" : ""}`}>
      <button
        onClick={onToggle}
        className={`w-6 h-6 rounded-lg border-2 flex items-center justify-center flex-shrink-0 mt-0.5 transition-all ${
          task.done ? "bg-primary border-primary" : "border-border hover:border-primary"
        }`}
      >
        {task.done && <Check size={13} className="text-white" strokeWidth={3} />}
      </button>

      <div className="flex-1 min-w-0">
        <p
          style={{ fontSize: "14px", fontWeight: 600 }}
          className={`text-foreground leading-tight ${task.done ? "line-through text-muted-foreground" : ""}`}
        >
          {task.title}
        </p>
        <div className="flex flex-wrap items-center gap-2 mt-1.5">
          <span className="px-2 py-0.5 rounded-lg bg-secondary text-secondary-foreground" style={{ fontSize: "11px", fontWeight: 600 }}>
            {task.course}
          </span>
          <span
            className={`px-2 py-0.5 rounded-lg border ${PRIORITY_COLORS[task.priority]}`}
            style={{ fontSize: "11px", fontWeight: 600 }}
          >
            {PRIORITY_LABELS[task.priority]}
          </span>
        </div>
        <p
          style={{ fontSize: "12px" }}
          className={`mt-1.5 ${isOverdue ? "text-red-500" : "text-muted-foreground"}`}
        >
          {isOverdue ? "⚠ " : ""}Deadline: {formatDeadline(task.deadline)}
        </p>
      </div>

      <div className="flex gap-1 flex-shrink-0">
        <button
          onClick={onEdit}
          className="w-8 h-8 rounded-xl bg-muted flex items-center justify-center hover:bg-secondary transition-colors"
        >
          <Pencil size={13} className="text-muted-foreground" />
        </button>
        <button
          onClick={onDelete}
          className="w-8 h-8 rounded-xl bg-muted flex items-center justify-center hover:bg-red-50 transition-colors"
        >
          <Trash2 size={13} className="text-red-400" />
        </button>
      </div>
    </div>
  );
}

function TaskModal({
  courses, editingTask, onClose, onSave
}: {
  courses: Course[];
  editingTask: Task | null;
  onClose: () => void;
  onSave: (data: Omit<Task, "id" | "done">) => void;
}) {
  const [title, setTitle] = useState(editingTask?.title ?? "");
  const [course, setCourse] = useState(editingTask?.course ?? (courses[0]?.name ?? ""));
  const [deadline, setDeadline] = useState(editingTask?.deadline ?? "");
  const [priority, setPriority] = useState<Task["priority"]>(editingTask?.priority ?? "sedang");

  function submit(e: React.FormEvent) {
    e.preventDefault();
    if (!title.trim() || !deadline) return;
    onSave({ title: title.trim(), course, deadline, priority });
  }

  return (
    <div className="fixed inset-0 z-50 flex items-end justify-center">
      <div className="absolute inset-0 bg-black/40 backdrop-blur-sm" onClick={onClose} />
      <div className="relative w-full bg-white rounded-t-3xl p-6 shadow-2xl max-w-lg">
        <div className="flex items-center justify-between mb-5">
          <h2 style={{ fontSize: "17px", fontWeight: 700 }} className="text-foreground">
            {editingTask ? "Edit Tugas" : "Tambah Tugas Baru"}
          </h2>
          <button
            onClick={onClose}
            className="w-8 h-8 rounded-xl bg-muted flex items-center justify-center"
          >
            <X size={16} className="text-muted-foreground" />
          </button>
        </div>

        <form onSubmit={submit} className="flex flex-col gap-4">
          <Field label="Judul tugas">
            <input
              value={title}
              onChange={e => setTitle(e.target.value)}
              placeholder="Contoh: Tugas UTS Algoritma"
              className="w-full px-4 py-3 rounded-xl bg-muted border border-border focus:outline-none focus:ring-2 focus:ring-primary/30 text-foreground"
              style={{ fontSize: "14px" }}
              required
            />
          </Field>

          <Field label="Mata kuliah">
            <div className="relative">
              <select
                value={course}
                onChange={e => setCourse(e.target.value)}
                className="w-full px-4 py-3 rounded-xl bg-muted border border-border appearance-none text-foreground pr-9"
                style={{ fontSize: "14px" }}
              >
                {courses.map(c => <option key={c.id} value={c.name}>{c.name}</option>)}
              </select>
              <ChevronDown size={15} className="absolute right-3 top-1/2 -translate-y-1/2 pointer-events-none text-muted-foreground" />
            </div>
          </Field>

          <Field label="Deadline">
            <input
              type="datetime-local"
              value={deadline}
              onChange={e => setDeadline(e.target.value)}
              className="w-full px-4 py-3 rounded-xl bg-muted border border-border focus:outline-none focus:ring-2 focus:ring-primary/30 text-foreground"
              style={{ fontSize: "14px" }}
              required
            />
          </Field>

          <Field label="Prioritas">
            <div className="grid grid-cols-3 gap-2">
              {(["tinggi", "sedang", "rendah"] as const).map(p => (
                <button
                  key={p}
                  type="button"
                  onClick={() => setPriority(p)}
                  className={`py-2.5 rounded-xl border transition-all ${
                    priority === p
                      ? p === "tinggi" ? "bg-red-500 border-red-500 text-white" :
                        p === "sedang" ? "bg-amber-500 border-amber-500 text-white" :
                        "bg-green-500 border-green-500 text-white"
                      : "bg-muted border-border text-muted-foreground"
                  }`}
                  style={{ fontSize: "12px", fontWeight: 600 }}
                >
                  {PRIORITY_LABELS[p]}
                </button>
              ))}
            </div>
          </Field>

          <button
            type="submit"
            className="w-full py-3.5 rounded-2xl bg-primary text-white mt-1"
            style={{ fontSize: "15px", fontWeight: 600 }}
          >
            {editingTask ? "Simpan Perubahan" : "Tambah Tugas"}
          </button>
        </form>
      </div>
    </div>
  );
}

function Field({ label, children }: { label: string; children: React.ReactNode }) {
  return (
    <div className="flex flex-col gap-1.5">
      <span style={{ fontSize: "12px", fontWeight: 600, textTransform: "uppercase", letterSpacing: "0.06em" }} className="text-muted-foreground">{label}</span>
      {children}
    </div>
  );
}
