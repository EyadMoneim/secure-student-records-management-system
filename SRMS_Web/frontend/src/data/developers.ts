export interface DeveloperContribution {
  id: string;
  title: string;
  category: string;
  description: string;
  reference: string;
}

export interface OrbitContributionNode {
  id: string;
  label: string;
  category: string;
  description: string;
  tag?: string;
  /** Angle in degrees around the central profile orb (0 = right, 90 = bottom). */
  angleDeg: number;
  /** Normalized radial distance factor (0.88–1.05). */
  radiusScale: number;
  /** Optional target developer ID when a mentor node links to a student teammate. */
  linkedDeveloperId?: string;
}

export interface DeveloperExternalLink {
  label: "GitHub" | "LinkedIn" | "Portfolio";
  url: string;
  handle: string;
}

export interface DeveloperOrbitConfig {
  /** Concentric developer ring (0 = inner featured ring, 1 = middle, 2 = outer). */
  ring: 0 | 1 | 2;
  /** Normalized horizontal semi-axis relative to stage base radius. */
  radiusX: number;
  /** Normalized vertical semi-axis relative to stage base radius. */
  radiusY: number;
  /** Subtle orbital plane inclination in radians. */
  tiltRad: number;
  /** Angular velocity in radians per second. */
  speedRad: number;
  /** Deterministic starting orbital angle in radians. */
  initialAngleRad: number;
  /** Controlled RGB accent for subtle orb glow. */
  glowRgb: string;
  /** Rim highlight hex color. */
  rimTint: string;
}

export interface DeveloperProfile {
  id: string;
  initial: string;
  photoUrl?: string;
  isLead?: boolean;
  isTa?: boolean;
  shortName: string;
  fullName: string;
  role: string;
  focusLabel: string;
  intro: string;
  mentorNote?: string;
  expertise: readonly string[];
  contributions: readonly DeveloperContribution[];
  orbitNodes: readonly OrbitContributionNode[];
  technologies: readonly string[];
  links: readonly DeveloperExternalLink[];
  orbit: DeveloperOrbitConfig;
}

/**
 * Verified SRMS engineering team roster (5 student developers + 1 TA mentor).
 * Responsibilities reflect the SRMS Final Documentation and confirmed team roles.
 * No metrics, percentages, biographies, or external links are fabricated.
 */
export const DEVELOPER_PROFILES: readonly DeveloperProfile[] = [
  {
    id: "eyad",
    initial: "E",
    photoUrl:
      "https://f49838zn07.ufs.sh/f/kOegvl1c9uGzLQrV1iT6NyOw3KncvUAzSM9sq0CW7hZHprk2",
    isLead: true,
    shortName: "Eyad",
    fullName: "Eyad Mohamed Ahmed Moneim",
    role: "Team Leader · Full-Stack & Security Architecture",
    focusLabel: "MLS · Bell–LaPadula · Frontend & GUI",
    intro:
      "Led the SRMS team across database security architecture and application delivery—owning Multilevel Security (MLS), Bell–LaPadula enforcement, secret data handling, the GUI and React web frontend, and end-to-end integration with the FastAPI backend.",
    expertise: [
      "Team Leadership",
      "Multilevel Security (MLS)",
      "Bell–LaPadula Model",
      "Secret Data Handling",
      "Frontend & GUI Engineering",
      "Application Integration",
    ],
    contributions: [
      {
        id: "eyad-leadership",
        category: "Team Leadership",
        title: "Team Coordination & End-to-End Integration",
        description:
          "Coordinated architecture, task alignment, and full-stack integration across the SQL Server security layer, FastAPI transport layer, and client interfaces so every role workflow operates against live database enforcement.",
        reference: "SRMS_Web Architecture · Role Dashboards",
      },
      {
        id: "eyad-mls",
        category: "Multilevel Security",
        title: "Bell–LaPadula Clearance & Secret Data Handling",
        description:
          "Owned the four-tier clearance model (Unclassified through Top Secret), No Read Up / No Write Down policy enforcement, Admin trusted-principal semantics, and UI deterrents on SECRET student and grade views.",
        reference: "03_Security_Context.sql · Clearance Levels 1–4",
      },
      {
        id: "eyad-frontend",
        category: "Frontend & GUI",
        title: "GUI Ownership & SRMS Web Application Stack",
        description:
          "Led the graphical client experience and React + TypeScript web interface—building the role-based dashboards, design system, interactive workflows, and session-safe API integration.",
        reference: "SRMS_Web/frontend · React 19 + TypeScript + Vite",
      },
    ],
    orbitNodes: [
      {
        id: "eyad-node-lead",
        label: "Team Leadership",
        category: "Coordination",
        description:
          "Guided technical direction, cross-layer alignment, and final delivery across all five student workstreams.",
        tag: "Team Leader",
        angleDeg: -148,
        radiusScale: 1.0,
      },
      {
        id: "eyad-node-mls",
        label: "Multilevel Security",
        category: "Security Architecture",
        description:
          "Structured four clearance classifications from Unclassified (Level 1) to Top Secret (Level 4) tied directly to SQL Server user context.",
        tag: "Levels 1–4",
        angleDeg: -90,
        radiusScale: 0.96,
      },
      {
        id: "eyad-node-blp",
        label: "Bell–LaPadula",
        category: "Access Policy",
        description:
          "Enforced No Read Up and No Write Down confidentiality rules while preserving Admin trusted-principal governance.",
        tag: "03_Security_Context.sql",
        angleDeg: -32,
        radiusScale: 1.0,
      },
      {
        id: "eyad-node-secret",
        label: "Secret Data Handling",
        category: "Confidentiality",
        description:
          "Protected sensitive grade and student displays with classification awareness, no-store API headers, and copy/export deterrents.",
        tag: "SECRET Guards",
        angleDeg: 32,
        radiusScale: 1.0,
      },
      {
        id: "eyad-node-gui",
        label: "Frontend & GUI",
        category: "User Experience",
        description:
          "Owned the GUI and led the React + TypeScript SRMS Web frontend, crafting clean role workspaces for all five SQL roles.",
        tag: "React 19 · Vite",
        angleDeg: 90,
        radiusScale: 0.96,
      },
      {
        id: "eyad-node-integration",
        label: "Application Integration",
        category: "Full-Stack",
        description:
          "Connected the frontend workflows to per-user FastAPI endpoints and live SQL Server stored procedures without weakening DB enforcement.",
        tag: "FastAPI + pyodbc",
        angleDeg: 148,
        radiusScale: 1.0,
      },
    ],
    technologies: [
      "SQL Server (T-SQL)",
      "Bell–LaPadula MLS",
      "React 19",
      "TypeScript",
      "Vite",
      "FastAPI",
      "UI Architecture",
    ],
    links: [
      {
        label: "GitHub",
        url: "https://github.com/EyadMoneim",
        handle: "@EyadMoneim",
      },
    ],
    orbit: {
      ring: 0,
      radiusX: 0.54,
      radiusY: 0.42,
      tiltRad: -0.21,
      speedRad: 0.235,
      initialAngleRad: -0.62,
      glowRgb: "124, 117, 230",
      rimTint: "#a9a3f5",
    },
  },
  {
    id: "ahmed-esmat",
    initial: "A",
    photoUrl:
      "https://f49838zn07.ufs.sh/f/kOegvl1c9uGzTGcJEDu6efABPcTHCDOZtMqSdgYyXVm19ju4",
    shortName: "Ahmed Esmat",
    fullName: "Ahmed Esmat Abdelmajed Kandel",
    role: "Database Security & Cryptography Engineer",
    focusLabel: "AES-256 · Schema · Authentication",
    intro:
      "Engineered the core database foundation and cryptographic protections—designing the layered SRMS schema, implementing AES-256 column encryption at rest, and building salted SHA2_512 authentication.",
    expertise: [
      "AES-256 Column Encryption",
      "Relational Schema Design",
      "Database Authentication",
      "Password Hashing",
    ],
    contributions: [
      {
        id: "esmat-encryption",
        category: "Cryptography",
        title: "AES-256 Encryption at Rest",
        description:
          "Configured the database master key, certificate, and symmetric key hierarchy using EncryptByKey and DecryptByKey to protect sensitive fields including grades, student identifiers, contact details, and usernames.",
        reference: "01_Database_Encryption.sql · SRMS_AES_Key",
      },
      {
        id: "esmat-schema",
        category: "Database Architecture",
        title: "Layered SRMS Database Schema",
        description:
          "Designed the core relational tables inside the isolated tbl schema—separating storage structures from the sec procedure boundary and rpt reporting views.",
        reference: "02_Tables.sql · tbl / sec / rpt Schemas",
      },
      {
        id: "esmat-auth",
        category: "Authentication",
        title: "Salted SHA2_512 Credential Verification",
        description:
          "Implemented one-way password hashing with random 32-byte salts and SHA2_512 verification inside sec.usp_Authenticate, returning verified role and clearance strictly from SQL Server.",
        reference: "sec.usp_Authenticate · PasswordHash & PasswordSalt",
      },
    ],
    orbitNodes: [
      {
        id: "esmat-node-aes",
        label: "AES-256 Encryption",
        category: "Data at Rest",
        description:
          "Protected sensitive academic and personal columns using SQL Server symmetric key encryption with on-demand decryption strictly inside procedures.",
        tag: "EncryptByKey / DecryptByKey",
        angleDeg: -146,
        radiusScale: 1.0,
      },
      {
        id: "esmat-node-schema",
        label: "Database Schema",
        category: "Data Modeling",
        description:
          "Built the seven-table SRMS data model across isolated tbl, sec, and rpt schemas supporting encryption and clearance metadata.",
        tag: "02_Tables.sql",
        angleDeg: -34,
        radiusScale: 1.0,
      },
      {
        id: "esmat-node-auth",
        label: "Authentication",
        category: "Identity Verification",
        description:
          "Paired per-user SQL Server login connections with sec.usp_Authenticate so role and clearance resolve directly inside the database.",
        tag: "sec.usp_Authenticate",
        angleDeg: 34,
        radiusScale: 0.98,
      },
      {
        id: "esmat-node-hash",
        label: "Password Hashing",
        category: "Credential Safety",
        description:
          "Eliminated plaintext password storage through per-account 32-byte random salts combined with one-way SHA2_512 hashing.",
        tag: "32-byte Salt · SHA2_512",
        angleDeg: 146,
        radiusScale: 0.98,
      },
    ],
    technologies: [
      "SQL Server Express",
      "T-SQL",
      "AES-256 Symmetric Keys",
      "SHA2_512 + Salt",
      "SQL Server Mixed Mode",
    ],
    links: [],
    orbit: {
      ring: 1,
      radiusX: 0.85,
      radiusY: 0.65,
      tiltRad: 0.17,
      speedRad: 0.18,
      initialAngleRad: 0.45,
      glowRgb: "136, 130, 236",
      rimTint: "#bdb8f7",
    },
  },
  {
    id: "sara",
    initial: "S",
    photoUrl:
      "https://f49838zn07.ufs.sh/f/kOegvl1c9uGzi6R6NoJq9R8U6YBsmWV2TKhwcoutbQynxEXO",
    shortName: "Sara",
    fullName: "Sara Hisham Sawi Mahmoud",
    role: "Access Control & Identity Management Engineer",
    focusLabel: "RBAC · GRANT / REVOKE / DENY",
    intro:
      "Designed and enforced the SRMS Role-Based Access Control model—defining the five SQL database roles, authoring explicit GRANT / REVOKE / DENY boundaries, and governing user management permissions.",
    expertise: [
      "Role-Based Access Control (RBAC)",
      "GRANT / REVOKE / DENY Matrix",
      "User Management",
      "Database Permission Enforcement",
    ],
    contributions: [
      {
        id: "sara-rbac",
        category: "Access Control",
        title: "Five-Role SQL RBAC Architecture",
        description:
          "Structured distinct least-privilege SQL Server database roles (Admin, Instructor, TA, Student, GuestRole) so database permissions govern every action regardless of client interface.",
        reference: "06_Roles_Permissions.sql · 5 SQL Roles",
      },
      {
        id: "sara-matrix",
        category: "SQL Permissions",
        title: "Explicit GRANT, REVOKE & DENY Boundaries",
        description:
          "Enforced zero direct access to SCHEMA::tbl via DENY while granting controlled EXECUTE rights exclusively on role-authorized sec.usp_* procedures and sanctioned rpt.* views.",
        reference: "DENY on SCHEMA::tbl · Explicit REVOKE Guards",
      },
      {
        id: "sara-users",
        category: "Identity Management",
        title: "User Directory & Role Administration",
        description:
          "Enabled Admin-scoped user listing, account creation, and controlled role updates while protecting sensitive password columns and preventing unauthorized privilege escalation.",
        reference: "sec.usp_ListUsers · sec.usp_CreateUser · sec.usp_UpdateUserRole",
      },
    ],
    orbitNodes: [
      {
        id: "sara-node-rbac",
        label: "Role-Based Access Control",
        category: "Authorization",
        description:
          "Established five least-privilege SQL roles separating Admin, Instructor, TA, Student, and Guest capabilities at the database engine layer.",
        tag: "5 Database Roles",
        angleDeg: -146,
        radiusScale: 1.0,
      },
      {
        id: "sara-node-perms",
        label: "SQL Permissions",
        category: "Privilege Matrix",
        description:
          "Applied GRANT, REVOKE, and DENY statements together so base tables in SCHEMA::tbl remain completely inaccessible directly.",
        tag: "GRANT / REVOKE / DENY",
        angleDeg: -34,
        radiusScale: 1.0,
      },
      {
        id: "sara-node-users",
        label: "User Management",
        category: "Identity Lifecycle",
        description:
          "Defined Admin user management workflows for reviewing accounts, creating entries with clearance levels, and updating roles safely.",
        tag: "Admin User Controls",
        angleDeg: 34,
        radiusScale: 0.98,
      },
      {
        id: "sara-node-enforce",
        label: "Permission Enforcement",
        category: "Defense in Depth",
        description:
          "Anchored authorization checks to SQL Server's USER_NAME() identity so client manipulation cannot bypass role restrictions.",
        tag: "USER_NAME() Guards",
        angleDeg: 146,
        radiusScale: 0.98,
      },
    ],
    technologies: [
      "SQL Server RBAC",
      "GRANT / REVOKE / DENY",
      "T-SQL",
      "Least-Privilege Design",
      "Schema Isolation",
    ],
    links: [],
    orbit: {
      ring: 1,
      radiusX: 0.85,
      radiusY: 0.65,
      tiltRad: 0.17,
      speedRad: 0.18,
      initialAngleRad: 3.59,
      glowRgb: "148, 141, 240",
      rimTint: "#cbc6fa",
    },
  },
  {
    id: "mahmoud",
    initial: "M",
    shortName: "Mahmoud",
    fullName: "Mahmoud Mostafa Elsayed",
    role: "Information Flow & Inference Control Engineer",
    focusLabel: "k ≥ 3 · Inference & Flow Control",
    intro:
      "Focused on preventing indirect disclosure and unauthorized data movement—implementing k-anonymity inference suppression on aggregate queries and reinforcing information flow controls across restricted views.",
    expertise: [
      "Inference Control",
      "k-Anonymity Suppression",
      "Information Flow Control",
      "Restricted Reporting Views",
    ],
    contributions: [
      {
        id: "mahmoud-k",
        category: "Inference Control",
        title: "k-Anonymity Threshold (k ≥ 3) Suppression",
        description:
          "Enforced minimum cohort thresholds in grade and attendance summary reporting so small course groups are suppressed rather than leaking individual student records through aggregates.",
        reference: "sec.usp_GetGradeStats · sec.usp_GetAttendanceSummary",
      },
      {
        id: "mahmoud-views",
        category: "Reporting Views",
        title: "Restricted Views & Aggregate Protection",
        description:
          "Built controlled reporting views that expose only authorized summary and public fields while preventing identifying cross-query inference against underlying student tables.",
        reference: "05_Views.sql · rpt.vw_* Restricted Views",
      },
      {
        id: "mahmoud-flow",
        category: "Information Flow",
        title: "Flow Control & No Write Down Discipline",
        description:
          "Protected sensitive data pathways against downward disclosure and unauthorized exfiltration, aligning database flow rules with client-side copy and export blocks on SECRET views.",
        reference: "Flow Control · No Write Down Policy",
      },
    ],
    orbitNodes: [
      {
        id: "mahmoud-node-k",
        label: "k-Anonymity Threshold",
        category: "Aggregate Privacy",
        description:
          "Requires at least k ≥ 3 distinct records before aggregate grade or attendance statistics are returned to callers.",
        tag: "k ≥ 3 Rule",
        angleDeg: -146,
        radiusScale: 1.0,
      },
      {
        id: "mahmoud-node-infer",
        label: "Inference Suppression",
        category: "Disclosure Prevention",
        description:
          "Blocks identifying statistical queries and restricts summary views so individual student performance cannot be deduced indirectly.",
        tag: "05_Views.sql",
        angleDeg: -34,
        radiusScale: 1.0,
      },
      {
        id: "mahmoud-node-flow",
        label: "Information Flow Control",
        category: "Confidentiality",
        description:
          "Constrains outbound movement of classified academic records across database views and client handling pathways.",
        tag: "SECRET Flow Policy",
        angleDeg: 34,
        radiusScale: 0.98,
      },
      {
        id: "mahmoud-node-nwd",
        label: "No Write Down",
        category: "MLS Alignment",
        description:
          "Reinforces downward write restrictions so higher-clearance contexts cannot leak classified values into lower-clearance storage.",
        tag: "Flow Integrity",
        angleDeg: 146,
        radiusScale: 0.98,
      },
    ],
    technologies: [
      "SQL Server Views",
      "k-Anonymity (k ≥ 3)",
      "Inference Control",
      "Information Flow Policy",
      "T-SQL",
    ],
    links: [],
    orbit: {
      ring: 2,
      radiusX: 1.14,
      radiusY: 0.85,
      tiltRad: -0.14,
      speedRad: 0.135,
      initialAngleRad: -1.38,
      glowRgb: "124, 117, 230",
      rimTint: "#b2acf6",
    },
  },
  {
    id: "abdelrahman",
    initial: "A",
    photoUrl:
      "https://f49838zn07.ufs.sh/f/kOegvl1c9uGzagPgifw8r4ZDCU9p7Gvk1ERVcYjnFLqohytz",
    shortName: "Abdelrahman",
    fullName: "Abdelrahman Eslam Ahmed Wageeh",
    role: "Backend Procedures & Quality Assurance Engineer",
    focusLabel: "Part B · Procedures · Test Suite",
    intro:
      "Implemented the Part B role-upgrade request workflow, authored course-staff operational stored procedures, and built the automated verification suite validating security rules across all roles.",
    expertise: [
      "Part B Role Requests",
      "T-SQL Stored Procedures",
      "Course-Staff Workflows",
      "Security Testing & QA",
    ],
    contributions: [
      {
        id: "abdelrahman-partb",
        category: "Part B Workflow",
        title: "Role Upgrade Request Lifecycle",
        description:
          "Implemented end-to-end role request submission, pending queue review, and Admin approval or denial—enforcing higher-role-only validation, single pending request rules, and blocking Admin self-requests.",
        reference: "sec.usp_SubmitRoleRequest · sec.usp_ReviewRoleRequest",
      },
      {
        id: "abdelrahman-staff",
        category: "Backend Procedures",
        title: "Course-Staff Stored Procedures",
        description:
          "Built scoped stored procedures for assigned courses, student rosters, gradebook management, and attendance tracking that enforce Instructor and TA Need-to-Know boundaries.",
        reference: "04_Stored_Procedures.sql · sec.usp_*",
      },
      {
        id: "abdelrahman-qa",
        category: "Quality Assurance",
        title: "Automated Security & Verification Suite",
        description:
          "Authored verification tests exercising encryption, RBAC denials, Bell–LaPadula rules, k-anonymity suppression, and the Part B approval workflow against live SQL Server execution.",
        reference: "08_Tests.sql · Cross-Role Verification",
      },
    ],
    orbitNodes: [
      {
        id: "abdelrahman-node-partb",
        label: "Role Upgrade Workflow",
        category: "Part B Implementation",
        description:
          "Delivers self-service role upgrade requests with Admin approval/denial and automatic role and clearance synchronization.",
        tag: "tbl.RoleRequests",
        angleDeg: -146,
        radiusScale: 1.0,
      },
      {
        id: "abdelrahman-node-procs",
        label: "Stored Procedures",
        category: "SQL Boundary",
        description:
          "Encapsulates SRMS operational writes and reads inside parameterized sec.usp_* stored procedures.",
        tag: "04_Stored_Procedures.sql",
        angleDeg: -34,
        radiusScale: 1.0,
      },
      {
        id: "abdelrahman-node-staff",
        label: "Course-Staff Procedures",
        category: "Need-to-Know",
        description:
          "Implements course assignments, rosters, grade entry, and attendance saving restricted to authorized instructors and TAs.",
        tag: "Instructor & TA Scope",
        angleDeg: 34,
        radiusScale: 0.98,
      },
      {
        id: "abdelrahman-node-qa",
        label: "Testing & Validation",
        category: "Quality Assurance",
        description:
          "Verifies positive workflows and negative security denials across all five SQL Server roles via repeatable test scripts.",
        tag: "08_Tests.sql",
        angleDeg: 146,
        radiusScale: 0.98,
      },
    ],
    technologies: [
      "T-SQL Stored Procedures",
      "SQL Server Testing",
      "Role Request Workflow",
      "RBAC Verification",
      "QA Automation",
    ],
    links: [],
    orbit: {
      ring: 2,
      radiusX: 1.14,
      radiusY: 0.85,
      tiltRad: -0.14,
      speedRad: 0.135,
      initialAngleRad: 1.76,
      glowRgb: "130, 123, 234",
      rimTint: "#bab4f7",
    },
  },
] as const;

export const TA_MENTOR: DeveloperProfile = {
  id: "eng-shahd",
  initial: "S",
  photoUrl:
    "https://f49838zn07.ufs.sh/f/kOegvl1c9uGz1zhGbs0ET3uob9JamKet68Pf2cYBA1CMwg7s",
  isTa: true,
  shortName: "Eng. Shahd",
  fullName: "Eng. Shahd",
  role: "Teaching Assistant · Project Mentor",
  focusLabel: "Academic Mentorship",
  intro:
    "Teaching Assistant and Project Mentor for the SRMS team, guiding academic milestones and supporting project evaluation across the five student engineering tracks.",
  mentorNote:
    "Additional biography and course profile details are intentionally omitted unless directly supplied.",
  expertise: [],
  contributions: [],
  orbitNodes: [
    {
      id: "shahd-link-eyad",
      label: "Eyad · MLS & Web",
      category: "Mentored Track",
      description:
        "Team leadership, Multilevel Security, Bell–LaPadula enforcement, and frontend/GUI integration.",
      tag: "Team Leader",
      angleDeg: -152,
      radiusScale: 1.0,
      linkedDeveloperId: "eyad",
    },
    {
      id: "shahd-link-esmat",
      label: "Ahmed Esmat · Crypto",
      category: "Mentored Track",
      description:
        "AES-256 encryption at rest, database schema architecture, and salted SHA2_512 authentication.",
      tag: "Database Security",
      angleDeg: -90,
      radiusScale: 0.96,
      linkedDeveloperId: "ahmed-esmat",
    },
    {
      id: "shahd-link-sara",
      label: "Sara · RBAC",
      category: "Mentored Track",
      description:
        "Five-role SQL RBAC design, GRANT / REVOKE / DENY boundaries, and user management.",
      tag: "Access Control",
      angleDeg: -28,
      radiusScale: 1.0,
      linkedDeveloperId: "sara",
    },
    {
      id: "shahd-link-mahmoud",
      label: "Mahmoud · Inference",
      category: "Mentored Track",
      description:
        "k-anonymity suppression (k ≥ 3), restricted reporting views, and information flow control.",
      tag: "Privacy & Flow",
      angleDeg: 34,
      radiusScale: 0.98,
      linkedDeveloperId: "mahmoud",
    },
    {
      id: "shahd-link-abdelrahman",
      label: "Abdelrahman · QA",
      category: "Mentored Track",
      description:
        "Part B role upgrade workflow, course-staff stored procedures, and security test suite.",
      tag: "Backend & QA",
      angleDeg: 146,
      radiusScale: 0.98,
      linkedDeveloperId: "abdelrahman",
    },
  ],
  technologies: [],
  links: [
    {
      label: "LinkedIn",
      url: "https://www.linkedin.com/in/shahdashraf2/",
      handle: "in/shahdashraf2",
    },
  ],
  orbit: {
    ring: 0,
    radiusX: 0.54,
    radiusY: 0.42,
    tiltRad: -0.2,
    speedRad: 0.21,
    initialAngleRad: 0.45,
    glowRgb: "217, 169, 98",
    rimTint: "#e6c387",
  },
};

export const ALL_ORBIT_MEMBERS: readonly DeveloperProfile[] = [
  TA_MENTOR,
  ...DEVELOPER_PROFILES,
];

export function getDeveloperById(id: string | null): DeveloperProfile | null {
  if (!id) return null;
  if (id === TA_MENTOR.id) return TA_MENTOR;
  return DEVELOPER_PROFILES.find((dev) => dev.id === id) ?? null;
}
