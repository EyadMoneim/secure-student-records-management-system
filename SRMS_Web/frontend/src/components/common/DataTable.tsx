import type { ReactNode } from "react";

export interface DataColumn<T> {
  key: string;
  header: string;
  render: (row: T) => ReactNode;
  align?: "left" | "right";
}

interface DataTableProps<T> {
  columns: DataColumn<T>[];
  rows: T[];
  rowKey: (row: T) => string | number;
  emptyMessage: string;
  secretDeterrent?: boolean;
}

export function DataTable<T>({
  columns,
  rows,
  rowKey,
  emptyMessage,
  secretDeterrent = false,
}: DataTableProps<T>) {
  if (rows.length === 0) {
    return (
      <div className="empty-state-box">
        <p className="empty-state-text">{emptyMessage}</p>
      </div>
    );
  }

  return (
    <div
      className={secretDeterrent ? "table-wrap table-wrap--secret" : "table-wrap"}
      onCopy={secretDeterrent ? (e) => e.preventDefault() : undefined}
      onCut={secretDeterrent ? (e) => e.preventDefault() : undefined}
    >
      <table className="data-table">
        <thead>
          <tr>
            {columns.map((col) => (
              <th
                key={col.key}
                className={col.align === "right" ? "text-right" : undefined}
              >
                {col.header}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {rows.map((row) => (
            <tr key={rowKey(row)}>
              {columns.map((col) => (
                <td
                  key={col.key}
                  className={col.align === "right" ? "text-right" : undefined}
                >
                  {col.render(row)}
                </td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  );
}
