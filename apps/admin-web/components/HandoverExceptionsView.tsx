'use client';

import { useCallback, useEffect, useState } from 'react';
import { ShieldAlert, CheckCircle2, XCircle, RefreshCw } from 'lucide-react';
import { api } from '../lib/api';

type HandoverException = {
  id: string;
  subject_type: string;
  subject_id: string;
  purpose: string;
  requested_by: string;
  reason: string;
  high_risk: boolean;
  status: string;
  approved_by?: string | null;
  decision_notes?: string | null;
  created_at: string;
};

export function HandoverExceptionsView() {
  const [rows, setRows] = useState<HandoverException[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState('');
  const [notesById, setNotesById] = useState<Record<string, string>>({});
  const [busyId, setBusyId] = useState<string | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    setError('');
    try {
      const res = await api.get<{ data: HandoverException[] }>('/admin/handover-exceptions');
      setRows(res.data?.data ?? []);
    } catch {
      setError('Unable to load handover verification exceptions.');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void load();
  }, [load]);

  async function decide(id: string, decision: 'approved' | 'rejected') {
    const notes = (notesById[id] ?? '').trim();
    if (notes.length < 5) {
      setError('Enter 5–500 characters of decision notes before approving or rejecting.');
      return;
    }
    setBusyId(id);
    setError('');
    try {
      await api.post(`/admin/handover-exceptions/${encodeURIComponent(id)}/decide`, { decision, notes });
      await load();
    } catch (e: unknown) {
      const msg = (e as { message?: string })?.message || 'Maker-checker decision failed.';
      setError(msg);
    } finally {
      setBusyId(null);
    }
  }

  return (
    <div className="space-y-4">
      <div className="flex items-center justify-between">
        <div>
          <h2 className="flex items-center gap-2 text-lg font-bold text-slate-900 dark:text-white">
            <ShieldAlert className="h-5 w-5 text-teal-600 dark:text-teal-400" />
            Handover Verification Exceptions (Maker-Checker)
          </h2>
          <p className="text-xs text-slate-500 dark:text-slate-400">
            Second-admin review for OTP exceptions. Does not bypass payment, COD, or ledger controls.
          </p>
        </div>
        <button
          type="button"
          onClick={() => void load()}
          className="inline-flex items-center gap-1.5 rounded-lg border border-slate-200 bg-white px-3 py-1.5 text-xs font-semibold text-slate-700 hover:bg-slate-50 dark:border-slate-700 dark:bg-slate-800 dark:text-slate-200"
        >
          <RefreshCw className="h-3.5 w-3.5" /> Refresh
        </button>
      </div>

      {error && (
        <div className="rounded-lg border border-red-200 bg-red-50 px-3 py-2 text-xs font-medium text-red-800 dark:border-red-900/50 dark:bg-red-950/40 dark:text-red-200">
          {error}
        </div>
      )}

      {loading ? (
        <p className="text-sm text-slate-500 dark:text-slate-400">Loading exceptions…</p>
      ) : rows.length === 0 ? (
        <div className="rounded-xl border border-slate-200 bg-white p-6 text-center text-sm text-slate-500 dark:border-slate-800 dark:bg-slate-900 dark:text-slate-400">
          No handover verification exceptions recorded.
        </div>
      ) : (
        <div className="space-y-3">
          {rows.map((row) => (
            <div
              key={row.id}
              className="rounded-xl border border-slate-200 bg-white p-4 dark:border-slate-800 dark:bg-slate-900"
            >
              <div className="flex flex-wrap items-center justify-between gap-2">
                <div className="text-sm font-semibold text-slate-900 dark:text-white">
                  {row.subject_type} · {row.purpose}
                  {row.high_risk && (
                    <span className="ml-2 rounded-full bg-amber-100 px-2 py-0.5 text-[11px] font-bold text-amber-800 dark:bg-amber-950/50 dark:text-amber-300">
                      High Risk
                    </span>
                  )}
                </div>
                <span className="rounded-full bg-slate-100 px-2.5 py-0.5 text-xs font-semibold text-slate-700 dark:bg-slate-800 dark:text-slate-300">
                  {row.status}
                </span>
              </div>
              <p className="mt-1 text-xs text-slate-500 dark:text-slate-400">
                Subject ID: {row.subject_id} · Requested by: {row.requested_by}
              </p>
              <p className="mt-2 text-sm text-slate-700 dark:text-slate-200">{row.reason}</p>

              {row.status === 'pending_approval' ? (
                <div className="mt-3 flex flex-col gap-2 sm:flex-row sm:items-center">
                  <input
                    type="text"
                    placeholder="Checker decision notes (5–500 chars)"
                    value={notesById[row.id] ?? ''}
                    onChange={(e) => setNotesById((prev) => ({ ...prev, [row.id]: e.target.value }))}
                    className="flex-1 rounded-lg border border-slate-200 bg-white px-3 py-1.5 text-xs text-slate-900 dark:border-slate-700 dark:bg-slate-800 dark:text-white"
                  />
                  <div className="flex gap-2">
                    <button
                      type="button"
                      disabled={busyId === row.id}
                      onClick={() => void decide(row.id, 'approved')}
                      className="inline-flex items-center gap-1 rounded-lg bg-emerald-600 px-3 py-1.5 text-xs font-semibold text-white hover:bg-emerald-700 disabled:opacity-50"
                    >
                      <CheckCircle2 className="h-3.5 w-3.5" /> Approve
                    </button>
                    <button
                      type="button"
                      disabled={busyId === row.id}
                      onClick={() => void decide(row.id, 'rejected')}
                      className="inline-flex items-center gap-1 rounded-lg bg-red-600 px-3 py-1.5 text-xs font-semibold text-white hover:bg-red-700 disabled:opacity-50"
                    >
                      <XCircle className="h-3.5 w-3.5" /> Reject
                    </button>
                  </div>
                </div>
              ) : (
                row.decision_notes && (
                  <p className="mt-2 text-xs text-slate-500 dark:text-slate-400">
                    Decision note: {row.decision_notes}
                  </p>
                )
              )}
            </div>
          ))}
        </div>
      )}
    </div>
  );
}
