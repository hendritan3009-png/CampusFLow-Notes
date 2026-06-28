import { BarChart, Bar, XAxis, YAxis, CartesianGrid, Tooltip, ResponsiveContainer, Cell } from "recharts";
import { TrendingUp, AlertTriangle, Clock, CheckCircle2 } from "lucide-react";
import type { Task } from "./HomeTab";

type Props = { tasks: Task[] };

const PRIORITY_COLORS = { tinggi: "#EF4444", sedang: "#F59E0B", rendah: "#10B981" };

export default function AnalisaTab({ tasks }: Props) {
  const active = tasks.filter(t => !t.done);
  const now = new Date();

  const sorted = [...active].sort(
    (a, b) => new Date(a.deadline).getTime() - new Date(b.deadline).getTime()
  );

  function daysUntil(iso: string) {
    const diff = new Date(iso).getTime() - now.getTime();
    return Math.ceil(diff / (1000 * 60 * 60 * 24));
  }

  function urgency(task: Task): { score: number; label: string; color: string } {
    const days = daysUntil(task.deadline);
    const priorityWeight = task.priority === "tinggi" ? 3 : task.priority === "sedang" ? 2 : 1;
    const score = priorityWeight * 10 - days;
    if (days <= 1) return { score, label: "Kritis", color: "#EF4444" };
    if (days <= 3) return { score, label: "Mendesak", color: "#F59E0B" };
    if (days <= 7) return { score, label: "Perlu diperhatikan", color: "#6366F1" };
    return { score, label: "Aman", color: "#10B981" };
  }

  // Chart data: tasks by course
  const byCourse: Record<string, { total: number; done: number }> = {};
  tasks.forEach(t => {
    if (!byCourse[t.course]) byCourse[t.course] = { total: 0, done: 0 };
    byCourse[t.course].total++;
    if (t.done) byCourse[t.course].done++;
  });
  const chartData = Object.entries(byCourse).map(([name, v]) => ({
    name: name.length > 10 ? name.slice(0, 10) + "…" : name,
    aktif: v.total - v.done,
    selesai: v.done,
  }));

  // Priority breakdown
  const highP = active.filter(t => t.priority === "tinggi").length;
  const medP = active.filter(t => t.priority === "sedang").length;
  const lowP = active.filter(t => t.priority === "rendah").length;

  return (
    <div className="flex flex-col gap-4 pb-24">
      {/* Header description */}
      <div className="bg-gradient-to-r from-indigo-500 to-violet-500 rounded-2xl p-4">
        <div className="flex items-center gap-2 mb-1">
          <TrendingUp size={16} className="text-white/80" />
          <span style={{ fontSize: "11px", fontWeight: 600, textTransform: "uppercase", letterSpacing: "0.06em" }} className="text-white/70">Analisa Deadline</span>
        </div>
        <p style={{ fontSize: "13px" }} className="text-white/80">
          Rekomendasi dihitung dari deadline, tingkat kesulitan, dan lama tugas menunggu.
        </p>
      </div>

      {/* Priority summary */}
      <div className="bg-white rounded-2xl border border-border shadow-sm p-4">
        <p style={{ fontSize: "13px", fontWeight: 700 }} className="text-foreground mb-3">Ringkasan Prioritas</p>
        <div className="grid grid-cols-3 gap-3">
          <PriorityPill label="Tinggi" count={highP} color="bg-red-50 text-red-600" dot="bg-red-500" />
          <PriorityPill label="Sedang" count={medP} color="bg-amber-50 text-amber-600" dot="bg-amber-500" />
          <PriorityPill label="Rendah" count={lowP} color="bg-green-50 text-green-600" dot="bg-green-500" />
        </div>
      </div>

      {/* Bar chart */}
      {chartData.length > 0 && (
        <div className="bg-white rounded-2xl border border-border shadow-sm p-4">
          <p style={{ fontSize: "13px", fontWeight: 700 }} className="text-foreground mb-3">Tugas per Mata Kuliah</p>
          <ResponsiveContainer width="100%" height={180}>
            <BarChart data={chartData} barSize={16} barCategoryGap="35%">
              <CartesianGrid strokeDasharray="3 3" stroke="#F0F1F5" vertical={false} />
              <XAxis dataKey="name" tick={{ fontSize: 11, fill: "#6B7280" }} axisLine={false} tickLine={false} />
              <YAxis allowDecimals={false} tick={{ fontSize: 11, fill: "#6B7280" }} axisLine={false} tickLine={false} width={24} />
              <Tooltip
                contentStyle={{ borderRadius: 12, border: "1px solid #E5E7EB", fontSize: 12 }}
                cursor={{ fill: "#F5F6FA" }}
              />
              <Bar dataKey="aktif" name="Aktif" fill="#4F46E5" radius={[6, 6, 0, 0]} />
              <Bar dataKey="selesai" name="Selesai" fill="#C7D2FE" radius={[6, 6, 0, 0]} />
            </BarChart>
          </ResponsiveContainer>
          <div className="flex gap-4 mt-2">
            <Legend color="bg-primary" label="Aktif" />
            <Legend color="bg-indigo-200" label="Selesai" />
          </div>
        </div>
      )}

      {/* Task urgency list */}
      <div>
        <p style={{ fontSize: "15px", fontWeight: 700 }} className="text-foreground mb-3">
          Urgensi Tugas {active.length > 0 ? `(${active.length})` : ""}
        </p>
        {active.length === 0 ? (
          <div className="bg-white rounded-2xl border border-border p-8 text-center">
            <div className="w-12 h-12 rounded-full bg-green-50 mx-auto mb-3 flex items-center justify-center">
              <CheckCircle2 size={22} className="text-green-500" />
            </div>
            <p style={{ fontSize: "14px", fontWeight: 600 }} className="text-foreground">Semua tugas selesai!</p>
            <p style={{ fontSize: "13px" }} className="text-muted-foreground mt-1">Tidak ada tugas aktif untuk dianalisa.</p>
          </div>
        ) : (
          <div className="flex flex-col gap-2">
            {sorted.map(task => {
              const u = urgency(task);
              const days = daysUntil(task.deadline);
              return (
                <div key={task.id} className="bg-white rounded-2xl border border-border shadow-sm p-4">
                  <div className="flex items-start gap-3">
                    <div
                      className="w-3 h-3 rounded-full flex-shrink-0 mt-1"
                      style={{ backgroundColor: PRIORITY_COLORS[task.priority] }}
                    />
                    <div className="flex-1 min-w-0">
                      <p style={{ fontSize: "14px", fontWeight: 600 }} className="text-foreground">{task.title}</p>
                      <p style={{ fontSize: "12px" }} className="text-muted-foreground mt-0.5">{task.course}</p>
                      <div className="flex items-center gap-2 mt-2">
                        <span
                          className="px-2.5 py-0.5 rounded-lg"
                          style={{ fontSize: "11px", fontWeight: 700, backgroundColor: u.color + "15", color: u.color }}
                        >
                          {u.label}
                        </span>
                        <span className="flex items-center gap-1 text-muted-foreground" style={{ fontSize: "12px" }}>
                          <Clock size={11} />
                          {days < 0 ? `${Math.abs(days)} hari lewat` : days === 0 ? "Hari ini" : `${days} hari lagi`}
                        </span>
                      </div>
                    </div>
                    {days <= 1 && (
                      <AlertTriangle size={18} className="text-red-400 flex-shrink-0" />
                    )}
                  </div>
                </div>
              );
            })}
          </div>
        )}
      </div>
    </div>
  );
}

function PriorityPill({ label, count, color, dot }: { label: string; count: number; color: string; dot: string }) {
  return (
    <div className={`rounded-xl p-3 ${color} flex flex-col gap-1`}>
      <div className="flex items-center gap-1.5">
        <div className={`w-2 h-2 rounded-full ${dot}`} />
        <span style={{ fontSize: "11px", fontWeight: 600 }}>{label}</span>
      </div>
      <span style={{ fontSize: "20px", fontWeight: 700 }}>{count}</span>
    </div>
  );
}

function Legend({ color, label }: { color: string; label: string }) {
  return (
    <div className="flex items-center gap-1.5">
      <div className={`w-3 h-3 rounded-sm ${color}`} />
      <span style={{ fontSize: "12px" }} className="text-muted-foreground">{label}</span>
    </div>
  );
}
