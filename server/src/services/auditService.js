const auditLogs = [];

export function recordAudit(entry) {
  auditLogs.unshift({
    ...entry,
    timestamp: new Date().toISOString(),
  });
  if (auditLogs.length > 200) {
    auditLogs.pop();
  }
}

export function getAuditLogs(limit = 50) {
  return auditLogs.slice(0, limit);
}
