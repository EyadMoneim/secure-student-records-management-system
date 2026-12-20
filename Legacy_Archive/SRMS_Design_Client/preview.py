"""SRMS design preview, wired to the real database.

`python preview.py` to click through, `--shots` to render PNGs.
Every screen reads and writes SQL Server through sec.usp_* procedures
(see db.py) - the sample data is gone; the numbers on screen are live.
"""
import sys, glob, os, json, datetime
from PySide6.QtCore import *
from PySide6.QtGui import *
from PySide6.QtWidgets import *
import db

BG, NAVY, GOLD, BLUSH, PEACH, ROSEDUST, TEXT = "#F8F5EE #17294D #D8B982 #E4ECF6 #5B7DB1 #D9A0A0 #1E2638".split()
PANEL, MUTED, LINE = "#FFFDF9", "#5C6780", "#E6E2D8"
LAV, LIME, ROSE = NAVY, NAVY, "#9A5B45"
HERE = os.path.dirname(os.path.abspath(__file__))
QSS = f"""*{{font-family:Inter;font-size:13px;color:{TEXT}}} QMainWindow,QDialog,#page{{background:{BG}}}
QLabel{{background:transparent}} #card{{background:{PANEL};border:1px solid {LINE};border-radius:16px}} #muted{{color:{MUTED}}}
#h1{{font-family:Lora;font-size:30px;font-weight:600;color:{NAVY}}} #h2{{font-family:Lora;font-size:16px;font-weight:600}} #big{{font-family:Lora;font-size:30px;font-weight:600}}
#side{{background:{NAVY}}} #side QLabel{{color:#F8F5EE}}
QPushButton{{background:{PANEL};border:1px solid {GOLD};border-radius:10px;min-height:18px;padding:8px 16px;font-weight:600;color:{NAVY}}}
QPushButton:hover{{background:{BLUSH};border-color:{NAVY}}} QPushButton#primary{{background:#24478F;color:#FFFDF9;border:0}} QPushButton#primary:hover{{background:#17346E}}
QPushButton#nav{{background:transparent;color:#C9D6EC;border:0;text-align:left;padding:11px 14px}} QPushButton#nav:hover{{background:#243A66}}
QPushButton#nav:checked{{background:{GOLD};color:{NAVY}}}
QLineEdit,QComboBox,QDateEdit{{background:{PANEL};border:1px solid #C9D3E3;border-radius:10px;padding:10px 12px}} QLineEdit:focus,QComboBox:focus,QDateEdit:focus{{border:2px solid {NAVY}}}
QComboBox::drop-down,QDateEdit::drop-down{{border:0;width:28px}} QComboBox::down-arrow,QDateEdit::down-arrow{{image:url("{HERE.replace(chr(92), "/")}/chevron.svg");width:12px;height:8px}} QComboBox QAbstractItemView{{background:{PANEL};selection-background-color:{BLUSH};selection-color:{TEXT}}}
QCalendarWidget QWidget#qt_calendar_navigationbar{{background:{NAVY};color:#F8F5EE}} QCalendarWidget QToolButton{{color:#F8F5EE;font-weight:600;background:transparent;border:0;padding:4px 8px}} QCalendarWidget QToolButton:hover{{background:#243A66;border-radius:6px}} QCalendarWidget QAbstractItemView:enabled{{background:{PANEL};color:{TEXT};selection-background-color:{GOLD};selection-color:{NAVY}}}
QTableWidget{{background:{PANEL};border:0;outline:0}} QTableWidget::item{{border-bottom:1px solid {LINE};padding:8px}}
QTableWidget::item:hover,QTableWidget::item:selected{{background:{BLUSH};color:{TEXT}}}
QHeaderView{{background:{BG};border:0}} QHeaderView::section{{background:{BG};color:{NAVY};font-weight:600;border:0;padding:11px 8px}}"""

def campus(p, w, h, dusk=False):
    """Editorial campus illustration on a 600 x 440 canvas, scaled to fill."""
    p.save(); p.setClipRect(0, 0, w, h, Qt.IntersectClip) if not dusk else None; s = min(w / 540, h / 440) if dusk else max(w / 600, h / 440); p.translate((w - 600 * s) / 2, h - 440 * s); p.scale(s, s); p.setPen(Qt.NoPen)
    def box(x, y, bw, bh, c, r=0): p.setBrush(QColor(c)); p.drawRoundedRect(QRectF(x, y, bw, bh), r, r)
    def poly(c, *pts): p.setBrush(QColor(c)); p.drawPolygon(QPolygonF([QPointF(*q) for q in pts]))
    def dot(x, y, r, c): p.setBrush(QColor(c)); p.drawEllipse(QPointF(x, y), r, r)
    None if dusk else box(-100, -100, 800, 600, BLUSH); dot(470, 90, 46, ROSEDUST)
    for x, y in (() if dusk else ((90, 80), (350, 55))):
        for dx, r in ((0, 17), (24, 25), (52, 15)): dot(x + dx, y, r, BG)
    poly(GOLD, (-20, 350), (110, 250), (260, 330), (430, 240), (620, 350), (620, 380), (-20, 380))
    box(95, 215, 410, 150, "#FBF3E4"); box(85, 205, 430, 14, NAVY)
    box(255, 95, 90, 110, "#FBF3E4"); poly(GOLD if dusk else NAVY, (245, 97), (300, 45), (355, 97)); box(298, 25, 4, 24, GOLD if dusk else TEXT); poly(PEACH, (302, 25), (330, 33), (302, 41))
    dot(300, 135, 24, NAVY); dot(300, 135, 19, "#FFFDF9"); p.setPen(QPen(QColor(TEXT), 3)); p.drawLine(300, 135, 300, 122); p.drawLine(300, 135, 310, 139); p.setPen(Qt.NoPen)
    for x in (112, 147, 182, 390, 425, 460):
        for y in (235, 295):
            box(x, y, 24, 40, "#E9C98C" if dusk else NAVY, 11); box(x + 11, y + 4, 2, 36, NAVY if dusk else BLUSH); box(x - 3, y + 40, 30, 4, PEACH)
    poly(PEACH, (212, 222), (300, 168), (388, 222)); poly("#FBF3E4", (236, 215), (300, 178), (364, 215)); box(216, 222, 168, 143, "#EFE4CF")
    box(275, 285, 50, 80, NAVY, 24); box(299, 292, 2, 73, ROSEDUST)
    for x in (226, 252, 338, 364): box(x, 230, 12, 130, "#FFFDF9"); box(x - 3, 226, 18, 7, PEACH); box(x - 3, 356, 18, 7, GOLD)
    for i in range(3): box(200 - i * 18, 365 + i * 9, 200 + i * 36, 9, ("#E9DCC3", "#DECFB2", "#D3C2A2")[i])
    box(-900, 390, 2400, 500, "#E4CBA0"); poly("#EFE4CF", (270, 392), (330, 392), (390, 460), (210, 460))
    for x, y, r in ((45, 300, 38), (78, 335, 28), (548, 290, 42), (515, 338, 26)):
        box(x - 4, y, 8, 392 - y, "#8A5A44"); dot(x, y, r, NAVY if r > 30 else "#5B7DB1"); dot(x - r * .3, y - r * .3, r * .45, "#D9A0A0")
    for i, c in enumerate((NAVY, PEACH, ROSEDUST)): box(70 + i * 4, 418 - i * 13, 82 - i * 9, 12, c, 3); box(76 + i * 4, 421 - i * 13, 4, 6, "#FFFDF9")
    poly(TEXT, (480, 395), (520, 380), (560, 395), (520, 410)); box(503, 402, 34, 14, TEXT, 4); box(554, 395, 2, 22, ROSEDUST); dot(555, 419, 4, ROSEDUST)
    p.restore()

def icon(kind):
    pm = QPixmap(20, 20); pm.fill(Qt.transparent); p = QPainter(pm); p.setRenderHint(QPainter.Antialiasing); p.setPen(QPen(QColor("#5B7DB1"), 2))
    if kind in ("users", "profile"): p.drawEllipse(6, 2, 8, 8); p.drawArc(3, 11, 14, 14, 0, 180 * 16)
    elif kind == "grades": p.drawPolygon(QPolygonF([QPointF(1, 8), QPointF(10, 4), QPointF(19, 8), QPointF(10, 12)])); p.drawArc(5, 7, 10, 10, 180 * 16, 180 * 16)
    elif kind == "attendance": p.drawRoundedRect(3, 3, 14, 15, 3, 3); p.drawLine(6, 11, 9, 14); p.drawLine(9, 14, 14, 8)
    elif kind in ("requests", "upgrade"): p.drawLine(10, 17, 10, 4); p.drawLine(10, 4, 5, 9); p.drawLine(10, 4, 15, 9)
    elif kind == "lock": p.drawRoundedRect(4, 9, 12, 9, 2, 2); p.drawArc(6, 2, 8, 12, 0, 180 * 16)
    elif kind in ("eye", "eyeoff"):
        path = QPainterPath(); path.moveTo(1, 10); path.quadTo(10, 1, 19, 10); path.quadTo(10, 19, 1, 10); p.drawPath(path); p.drawEllipse(QPointF(10, 10), 2.6, 2.6)
        if kind == "eyeoff": p.drawLine(3, 17, 17, 3)
    else: p.drawPolyline(QPolygonF([QPointF(2, 9), QPointF(10, 2), QPointF(18, 9)])); p.drawRect(5, 9, 10, 8)
    p.end(); return QIcon(pm)

def label(t, n=""):
    w = QLabel(t); w.setObjectName(n); w.setWordWrap(True); return w
def button(t, f=None, primary=False):
    w = QPushButton(t); w.setObjectName("primary" if primary else ""); w.setCursor(Qt.PointingHandCursor)
    if f: w.clicked.connect(lambda _=False: f())
    return w
def row(*ws):
    h = QHBoxLayout(); h.setSpacing(16)
    for w in ws: h.addStretch() if w is None else h.addWidget(w)
    return h
def card(title, *ws):
    f = QFrame(); f.setObjectName("card"); v = QVBoxLayout(f); v.setContentsMargins(22, 18, 22, 18); v.setSpacing(10)
    if title: v.addWidget(label(title, "h2"))
    for w in ws: v.addLayout(w) if isinstance(w, QLayout) else v.addWidget(w)
    if not any(isinstance(w, (QTableWidget, Art)) for w in ws): v.addStretch()
    return f

class Lift(QPushButton):
    """Button whose shadow rises on hover and settles on press."""
    def __init__(self, t):
        super().__init__(t); self.fx = QGraphicsDropShadowEffect(self, blurRadius=8, offset=QPointF(0, 4)); self.fx.setColor(QColor(36, 71, 143, 110)); self.setGraphicsEffect(self.fx)
        self.a = QPropertyAnimation(self.fx, b"blurRadius", self); self.a.setDuration(160)
    def to(self, v): self.a.stop(); self.a.setEndValue(v); self.a.start()
    def enterEvent(self, e): self.to(28); super().enterEvent(e)
    def leaveEvent(self, e): self.to(8); super().leaveEvent(e)
    def mousePressEvent(self, e): self.to(2); super().mousePressEvent(e)
    def mouseReleaseEvent(self, e): self.to(28); super().mouseReleaseEvent(e)

class Art(QWidget):
    def __init__(self, fn, h=0, w=0):
        super().__init__(); self.fn = fn
        if h: self.setFixedHeight(h)
        if w: self.setFixedWidth(w)
    def paintEvent(self, _):
        p = QPainter(self); p.setRenderHint(QPainter.Antialiasing); self.fn(p, self.width(), self.height())
def text(p, rect, s, size, color=TEXT, bold=False, align=Qt.AlignLeft | Qt.AlignVCenter):
    f = QFont("Lora" if size > 20 else "Inter"); f.setPixelSize(size); f.setWeight(QFont.DemiBold if bold else QFont.Normal)
    p.setFont(f); p.setPen(QColor(color)); p.drawText(QRectF(*rect), align | Qt.TextWordWrap, s)

def hero(title, sub, chip):
    def paint(p, w, h):
        clip = QPainterPath(); clip.addRoundedRect(0, 0, w, h, 18, 18); p.setClipPath(clip); p.fillRect(0, 0, w, h, QColor(NAVY))
        p.save(); p.translate(w - 330, 0); campus(p, 330, h); p.restore()
        text(p, (28, 18, w - 370, 42), title, 29, "#F8F5EE", True); text(p, (28, 64, w - 370, 24), sub, 14, "#C9D6EC")
        p.setPen(Qt.NoPen); p.setBrush(QColor(GOLD)); p.drawRoundedRect(28, 100, 270, 26, 13, 13); text(p, (28, 100, 270, 26), chip, 12, TEXT, True, Qt.AlignCenter)
    return Art(paint, 142)

def stat(name, value, note, color=NAVY):
    def paint(p, w, h):
        tint = {"#17294D": BLUSH, "#9A5B45": "#FCE3D5"}.get(color, "#F7EBD3")
        p.setPen(Qt.NoPen); p.setBrush(QColor(PANEL)); p.drawRoundedRect(0, 0, w, h, 16, 16); p.setBrush(QColor(tint)); p.drawRoundedRect(14, 16, 8, h - 32, 4, 4)
        text(p, (36, 10, w - 40, 20), name, 13, MUTED); text(p, (36, 30, w - 40, 36), value, 28, color, True); text(p, (36, 66, w - 40, 18), note, 12, MUTED)
    return Art(paint, 94)

def bars(data, top=100):
    def paint(p, w, h):
        if not data:
            return
        step = w / len(data)
        for k in range(4):
            p.setPen(QPen(QColor(LINE), 1)); y = 20 + k * (h - 48) / 3; p.drawLine(0, int(y), w, int(y))
        for i, (n, v) in enumerate(data):
            bh = (h - 48) * v / top; x = i * step + step / 2 - 18
            p.setPen(Qt.NoPen); p.setBrush(QColor((NAVY, GOLD, PEACH, ROSEDUST, NAVY)[i % 5])); p.drawRoundedRect(QRectF(x, h - 28 - bh, 36, bh), 7, 7)
            text(p, (x - 12, h - 46 - bh, 60, 16), str(v), 12, bold=True, align=Qt.AlignCenter); text(p, (x - 27, h - 22, 90, 18), n, 11, MUTED, align=Qt.AlignCenter)
    w = Art(paint); w.setMinimumHeight(170); return w

def trend(data):
    def paint(p, w, h):
        if not data:
            return
        top = max(d[1] for d in data) or 1
        if len(data) > 1:
            pts = [QPointF(30 + i * (w - 60) / (len(data) - 1), h - 30 - (h - 58) * v / top) for i, (_, v) in enumerate(data)]
        else:
            pts = [QPointF(w / 2, h - 30 - (h - 58) * data[0][1] / top)]
        area = QPolygonF([QPointF(30, h - 28)] + pts + [QPointF(w - 30, h - 28)]); p.setPen(Qt.NoPen); p.setBrush(QColor(BLUSH)); p.drawPolygon(area)
        p.setPen(QPen(QColor(NAVY), 3)); p.drawPolyline(QPolygonF(pts))
        for q, (n, v) in zip(pts, data):
            p.setBrush(QColor(PEACH)); p.setPen(QPen(QColor("#FFFDF9"), 2)); p.drawEllipse(q, 5, 5)
            text(p, (q.x() - 30, q.y() - 24, 60, 16), str(v), 12, bold=True, align=Qt.AlignCenter); text(p, (q.x() - 30, h - 22, 60, 18), n, 11, MUTED, align=Qt.AlignCenter)
    w = Art(paint); w.setMinimumHeight(170); return w

def donut(data, unit):
    def paint(p, w, h):
        d = min(h - 24, w * .46, 160); r = QRectF(12, (h - d) / 2, d, d); total = sum(v for _, v, _ in data); a = 90 * 16
        if total:
            for _, v, c in data:
                span = int(360 * 16 * v / total); p.setPen(QPen(QColor(c), 20, Qt.SolidLine, Qt.FlatCap)); p.drawArc(r, a, -span); a -= span
        text(p, (r.x(), r.center().y() - 28, d, 32), str(total), 27, bold=True, align=Qt.AlignCenter); text(p, (r.x(), r.center().y() + 6, d, 18), unit, 11, MUTED, align=Qt.AlignCenter)
        for i, (n, v, c) in enumerate(data):
            y = h / 2 - len(data) * 12 + i * 24; p.setPen(Qt.NoPen); p.setBrush(QColor(c)); p.drawRoundedRect(QRectF(d + 40, y + 5, 10, 10), 3, 3)
            text(p, (d + 58, y, w - d - 90, 20), n, 12); text(p, (w - 32, y, 28, 20), str(v), 12, MUTED, align=Qt.AlignRight)
    w = Art(paint); w.setMinimumHeight(170); return w

def feed(*items):
    def paint(p, w, h):
        if not items:
            return
        step = min(h / len(items), 48)
        for i, (a, b) in enumerate(items):
            y = i * step; p.setPen(Qt.NoPen); p.setBrush(QColor((NAVY, PEACH, ROSEDUST, GOLD)[i % 4])); p.drawEllipse(QPointF(8, y + 12), 5, 5)
            text(p, (24, y + 2, w - 24, 20), a, 13, bold=True); text(p, (24, y + 22, w - 24, 18), b, 12, MUTED)
    w = Art(paint); w.setMinimumHeight(len(items) * 44); return w

class Pill(QStyledItemDelegate):
    C = {"Top Secret": ("#FCE3D5", "#8F4424"), "Secret": ("#FCE3D5", "#8F4424"), "Confidential": ("#F7EBD3", "#72561F"), "Unclassified": ("#E9EDF3", "#4A556E"), "Present": (BLUSH, NAVY), "Absent": ("#FCE3D5", "#8F4424"), "Pending": ("#F7EBD3", "#72561F"), "Denied": ("#FCE3D5", "#8F4424")}
    def paint(self, p, o, i):
        s = str(i.data())
        if s not in self.C: return super().paint(p, o, i)
        bg, fg = self.C[s]; p.save(); p.setRenderHint(QPainter.Antialiasing); r = QRectF(o.rect.x() + 8, o.rect.center().y() - 12, 100, 24)
        p.setPen(Qt.NoPen); p.setBrush(QColor(bg)); p.drawRoundedRect(r, 12, 12); text(p, (r.x(), r.y(), 100, 24), s, 12, fg, True, Qt.AlignCenter); p.restore()

class Choice(Pill):
    """Cell that keeps the pill look but is edited through a combo box
    (attendance status: Present / Absent / not recorded)."""
    def __init__(self, options, parent=None):
        super().__init__(parent); self.options = options
    def createEditor(self, parent, option, index):
        editor = QComboBox(parent); editor.addItems(self.options); return editor
    def setEditorData(self, editor, index):
        value = str(index.data() or "")
        if value in self.options: editor.setCurrentText(value)
    def setModelData(self, editor, model, index):
        model.setData(index, editor.currentText())

class SecretTable(QTableWidget):
    """Grades / attendance carry classification SECRET: copying, cutting and
    pasting are refused by the widget itself (Bonus 4.3), so the 'copy and
    export disabled' note on screen is literally true."""
    def keyPressEvent(self, e):
        if e.matches(QKeySequence.Copy) or e.matches(QKeySequence.Cut) or e.matches(QKeySequence.Paste):
            e.ignore()
            return
        super().keyPressEvent(e)

def table(heads, rows, secret=False):
    t = (SecretTable if secret else QTableWidget)(len(rows), len(heads)); t.setHorizontalHeaderLabels(heads); t.setItemDelegate(Pill(t)); t.verticalHeader().hide()
    t.verticalHeader().setDefaultSectionSize(46); t.setShowGrid(False); t.horizontalHeader().setSectionResizeMode(QHeaderView.Stretch)
    t.horizontalHeader().setDefaultAlignment(Qt.AlignLeft); t.setEditTriggers(QTableWidget.NoEditTriggers); t.setSelectionBehavior(QTableWidget.SelectRows); t.setFocusPolicy(Qt.NoFocus)
    for r, vals in enumerate(rows):
        for c, v in enumerate(vals): t.setItem(r, c, QTableWidgetItem(v))
    return t
def listing(title, heads, rows, *tools):
    t = table(heads, rows); s = QLineEdit(placeholderText="Search"); s.setFixedWidth(240)
    s.textChanged.connect(lambda q: [t.setRowHidden(r, not any(q.lower() in t.item(r, c).text().lower() for c in range(t.columnCount()))) for r in range(t.rowCount())])
    return card("", row(label(title, "h2"), None, s, *tools), t)

def toast(w, msg):
    t = label(msg); t.setParent(w.window()); t.setStyleSheet(f"background:#FFFDF9;border:1px solid {NAVY};border-radius:10px;padding:14px"); t.setFixedWidth(340); t.adjustSize()
    t.move(w.window().width() - 366, w.window().height() - t.height() - 24); t.show(); QTimer.singleShot(3000, t.deleteLater)
def act(name, msg, primary=False):
    b = button(name, primary=primary); b.clicked.connect(lambda: toast(b, msg)); return b
def combo(*items):
    c = QComboBox(); c.addItems(items); c.setMinimumWidth(170); return c
def secret(w):
    return [label("Secret: copy and export disabled", "muted"), button("Export", lambda: notice(w))]

def notice(w):
    d = QMessageBox(w); d.setWindowTitle("Export blocked"); d.setText("Export blocked\n\nThis information is classified SECRET and cannot be exported, printed or copied."); d.exec()

def add_user(w):
    d = QDialog(w); d.setWindowTitle("Add user"); d.setFixedWidth(400); v = QVBoxLayout(d); v.setContentsMargins(28, 24, 28, 24); v.setSpacing(10)
    name = QLineEdit(); pwd = QLineEdit(); pwd.setEchoMode(QLineEdit.Password)
    role = combo("Student", "TA", "Instructor", "Guest")
    problem = label(""); problem.setStyleSheet("color:#9B3022;font-weight:600"); problem.setWordWrap(True)
    def create():
        if not name.text().strip() or not pwd.text():
            problem.setText("Username and password are required."); return
        try:
            db.execute("sec.usp_CreateUser", name.text().strip(), pwd.text(),
                       role.currentText(), db.ROLE_CLEARANCE[role.currentText()])
        except db.DbError as e:
            problem.setText(str(e)); return
        d.accept()
        toast(w, "User %s created." % name.text().strip())
        if getattr(w, "key", None) == "users": w.go("users")   # refresh the visible list
    for x in (label("Add user", "h1"), label("Username"), name, label("Password"), pwd, label("Role"), role, problem, button("Create user", create, True)): v.addWidget(x)
    d.exec()

# The five demo accounts of the seed script.  Used ONLY by --shots to render
# the screenshots without typing; interactive use types them at the login.
DEMO = {"Admin": ("srms_admin", "Admin#123"), "Instructor": ("srms_instructor", "Instr#123"),
        "TA": ("srms_ta", "TA#123"), "Student": ("srms_student", "Stud#123"),
        "Guest": ("srms_guest", "Guest#123")}

def code_of(course_name):
    """'CS101 - Database Security' -> 'CS101'."""
    return (course_name or "").split(" - ")[0].strip()

def title_of(course_name):
    """'CS101 - Database Security' -> 'Database Security'."""
    parts = (course_name or "").split(" - ", 1)
    return parts[1].strip() if len(parts) == 2 else (course_name or "")

def pct(part, whole):
    return int(round(100.0 * part / whole)) if whole else 0

def staff_sessions(course_ids, window=30):
    """Real attendance sessions of the last `window` days.

    usp_GetAttendanceRoster answers one course-day, so the whole window is
    fetched on a single connection; a day without any record is not a
    session.  -> [(date, present, recorded)] in chronological order.
    """
    if not course_ids:
        return []
    today = datetime.date.today()
    days = [today - datetime.timedelta(days=i) for i in range(window)]
    calls = [("sec.usp_GetAttendanceRoster", (cid, day))
             for day in days for cid in course_ids]
    results = db.query_batch(calls)
    sessions = []
    for i, day in enumerate(days):
        present = recorded = 0
        for rows in results[i * len(course_ids):(i + 1) * len(course_ids)]:
            for row in rows:
                if row["Present"] is not None:
                    recorded += 1
                    present += 1 if row["Present"] else 0
        if recorded:
            sessions.append((day, present, recorded))
    sessions.sort(key=lambda s: s[0])
    return sessions

def build(key, win):
    pg = QWidget(); pg.setObjectName("page"); v = QVBoxLayout(pg); v.setContentsMargins(30, 26, 30, 26); v.setSpacing(18)
    add = v.addWidget; line = lambda *w: v.addLayout(row(*w))
    def title(t, sub): add(label(t, "h1")); add(label(sub, "muted"))
    def go(name, to, primary=False): return button(name, lambda: win.go(to), primary)
    def grid(*rows):
        for r in rows: v.addLayout(row(*r), 1)
    def stats(*s): line(*[stat(*x) for x in s])
    O = "#9A5B45"; Y = "#8A6426"
    if key == "admin":
        users = db.query("sec.usp_ListUsers")
        reqs = db.query("sec.usp_ListPendingRoleRequests")
        courses = db.query("sec.usp_GetAssignedCourses")
        public = db.query("sec.usp_GetPublicCourses")
        rosters = {c["CourseID"]: db.query("sec.usp_GetStudentsInCourse", c["CourseID"]) for c in courses}
        enrolled = {s["StudentID"] for rows in rosters.values() for s in rows}
        by_role = {}
        for u in users: by_role[u["Role"]] = by_role.get(u["Role"], 0) + 1
        waiting = len(reqs)
        hero_sub = ("%d role request%s waiting for your decision." % (waiting, "" if waiting == 1 else "s")) if waiting else "No role requests are waiting for a decision."
        add(hero("Good morning, Admin", hero_sub, "Clearance: " + db.clearance_label(db.current_clearance())))
        stats(("Accounts", str(len(users)), "one per role" if all(v == 1 for v in by_role.values()) else "%d roles" % len(by_role)),
              ("Students enrolled", str(len(enrolled)), "across %d courses" % len(courses), Y),
              ("Public courses", str(len(public)), "visible to guests"),
              ("Pending requests", str(waiting), ("oldest from " + db.iso(reqs[0]["DateSubmitted"])) if reqs else "nothing waiting", O))
        role_charts = [(r, by_role.get(r, 0), c) for r, c in (("Admin", NAVY), ("Instructor", GOLD), ("TA", PEACH), ("Student", ROSEDUST), ("Guest", "#F2BFA7"))]
        today = datetime.date.today(); week = [0] * 7
        for r in reqs:
            d = r["DateSubmitted"].date() if isinstance(r["DateSubmitted"], datetime.datetime) else r["DateSubmitted"]
            if isinstance(d, datetime.date) and (today - d).days < 7: week[d.weekday()] += 1
        day_names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        events = [(r["DateSubmitted"], "%s asked for %s" % (r["Username"], r["RequestedRole"]), db.iso(r["DateSubmitted"])) for r in reqs]
        events += [(u["CreatedAt"], "%s account created" % u["Username"], db.iso(u["CreatedAt"])) for u in users if u.get("CreatedAt")]
        events.sort(key=lambda e: e[0] or datetime.datetime.min, reverse=True)
        feed_rows = [(t, note) for _, t, note in events[:3]] or [("Queue is clear", "Nothing recent")]
        grid((card("Users by role", donut(role_charts, "users")), card("Enrollment by course", bars([(code_of(c["CourseName"]), len(rosters[c["CourseID"]])) for c in courses], max([len(r) for r in rosters.values()] + [1])))),
             (card("Role requests this week", trend([(day_names[i], week[i]) for i in range(7)])), card("Recent activity", feed(*feed_rows)), card("Quick actions", go("Review requests", "requests", True), go("Manage users", "users"), button("Add user", lambda: add_user(win)))))
    elif key == "instructor":
        courses = db.query("sec.usp_GetAssignedCourses")
        ids = [c["CourseID"] for c in courses]
        codes = [code_of(c["CourseName"]) for c in courses]
        rosters = {c["CourseID"]: db.query("sec.usp_GetStudentsInCourse", c["CourseID"]) for c in courses}
        gstats = {r["CourseID"]: r for r in db.query("sec.usp_GetGradeStats")}
        astats = {r["CourseID"]: r for r in db.query("sec.usp_GetAttendanceSummary")}
        sheets = {cid: db.query("sec.usp_GetCourseGrades", cid) for cid in ids}
        sessions = staff_sessions(ids)
        students = {s["StudentID"] for rows in rosters.values() for s in rows}
        graded = sum(g["GradeCount"] for g in gstats.values())
        average = round(sum(float(g["AvgGrade"]) * g["GradeCount"] for g in gstats.values()) / graded) if graded else None
        present = sum(a["PresentCount"] for a in astats.values())
        recorded = sum(a["TotalRecords"] for a in astats.values())
        recorded_today = any(d == datetime.date.today() for d, _, _ in sessions)
        if not codes: hero_sub = "No courses are assigned to this account."
        elif not recorded_today: hero_sub = "%s attendance for today has not been recorded." % codes[0]
        else: hero_sub = "Attendance for today has already been recorded."
        add(hero("Your teaching day", hero_sub, "Clearance: " + db.clearance_label(db.current_clearance())))
        stats(("Assigned courses", str(len(codes)), ", ".join(codes) or "-"),
              ("Students", str(len(students)), "enrolled", Y),
              ("Class average", "—" if average is None else str(average), "out of 100"),
              ("Attendance", "%d%%" % pct(present, recorded), "last %d session%s" % (len(sessions), "" if len(sessions) == 1 else "s") if sessions else "no sessions yet", O))
        values = [float(s["Value"]) for rows in sheets.values() for s in rows if s["Value"] is not None]
        buckets = [("0–59", sum(1 for x in values if x < 60)), ("60–69", sum(1 for x in values if 60 <= x < 70)),
                   ("70–79", sum(1 for x in values if 70 <= x < 80)), ("80–89", sum(1 for x in values if 80 <= x < 90)),
                   ("90–100", sum(1 for x in values if 90 <= x <= 100))]
        per_student = {}
        for rows in sheets.values():
            for s in rows:
                if s["Value"] is not None: per_student.setdefault(s["StudentName"], []).append(float(s["Value"]))
        perf = [(name.split()[0], round(sum(v) / len(v))) for name, v in sorted(per_student.items())]
        name_of = {c["CourseID"]: c["CourseName"] for c in courses}
        grade_events = [(s["DateEntered"], "Grade entered", "%s, %s" % (s["StudentName"], code_of(name_of[cid])))
                        for cid, rows in sheets.items() for s in rows if s["DateEntered"]]
        grade_events.sort(key=lambda e: e[0], reverse=True)
        activity = [(t, note) for _, t, note in grade_events[:3]]
        if not activity: activity = [("Attendance saved", db.iso(d)) for d, _, _ in reversed(sessions[-3:])] or [("Nothing yet", "No recorded activity")]
        grid((card("Grade distribution", bars(buckets, max([n for _, n in buckets] + [1]))), card("Attendance by session, %", trend([(d.strftime("%a"), pct(p, r)) for d, p, r in sessions]))),
             (card("Student performance", bars(perf)), card("Recent activity", feed(*activity)), card("Quick actions", go("Record attendance", "attendance", True), go("Open gradebook", "grades"))))
    elif key == "ta":
        courses = db.query("sec.usp_GetAssignedCourses")
        ids = [c["CourseID"] for c in courses]
        codes = [code_of(c["CourseName"]) for c in courses]
        rosters = {c["CourseID"]: db.query("sec.usp_GetStudentsInCourse", c["CourseID"]) for c in courses}
        astats = {r["CourseID"]: r for r in db.query("sec.usp_GetAttendanceSummary")}
        sessions = staff_sessions(ids)
        students = {s["StudentID"] for rows in rosters.values() for s in rows}
        present = sum(a["PresentCount"] for a in astats.values())
        absent = sum(a["AbsentCount"] for a in astats.values())
        recorded = present + absent
        support = ("You support %s. " % ", ".join(codes)) if codes else "No course is assigned yet. "
        add(hero("Ready for the lab", support + "Grades are not part of the TA role.", "Clearance: " + db.clearance_label(db.current_clearance())))
        stats(("Assigned courses", str(len(codes)), ", ".join(codes) or "-"),
              ("Students", str(len(students)), "enrolled", Y),
              ("Attendance rate", "%d%%" % pct(present, recorded), "last %d session%s" % (len(sessions), "" if len(sessions) == 1 else "s") if sessions else "no sessions yet"),
              ("Absences", str(absent), "all sessions", O))
        roster_feed = [(s["FullName"], "Student %d" % s["StudentID"]) for rows in rosters.values() for s in rows][:3] or [("No students", "")]
        activity = [("Attendance saved", db.iso(d)) for d, _, _ in reversed(sessions[-3:])] or [("Nothing yet", "No attendance recorded")]
        grid((card("Attendance trend, %", trend([(d.strftime("%a"), pct(p, r)) for d, p, r in sessions])), card("Attendance status", donut([("Present", present, NAVY), ("Absent", absent, PEACH)], "records"))),
             (card("%s students" % (codes[0] if codes else "Course"), feed(*roster_feed)), card("Recent activity", feed(*activity)), card("Quick actions", go("Record attendance", "attendance", True))))
    elif key == "student":
        grades = db.query("sec.usp_GetStudentGrades")
        attendance = db.query("sec.usp_GetOwnAttendance")
        profile = (db.query("sec.usp_GetStudentProfile") or [{}])[0]
        courses_seen = {g["CourseID"] for g in grades} | {a["CourseID"] for a in attendance}
        present = sum(1 for a in attendance if a["Status"])
        total = len(attendance)
        values = [float(g["GradeValue"]) for g in grades if g["GradeValue"] is not None]
        average = round(sum(values) / len(values), 1) if values else None
        first = (profile.get("FullName") or db.current_user()).split()[0]
        add(hero("Welcome back, %s" % first, "Your results and attendance in one place.",
                 "Clearance: " + db.clearance_label(profile.get("ClearanceLevel") or db.current_clearance())))
        stats(("Courses", str(len(courses_seen)), "this term"),
              ("Attendance", "%d%%" % pct(present, total), "%d of %d sessions" % (present, total)),
              ("Published grades", str(len(grades)), "released so far", Y),
              ("Average", "—" if average is None else str(average), "published grades only", O))
        by_course = {}
        for a in attendance:
            bucket = by_course.setdefault(code_of(a["CourseName"]), [0, 0])
            bucket[1] += 1
            if a["Status"]: bucket[0] += 1
        att_bars = [(c, pct(p, n)) for c, (p, n) in by_course.items()]
        grade_bars = [(code_of(g["CourseName"]), float(g["GradeValue"])) for g in grades if g["GradeValue"] is not None]
        recent = [("%s: %s" % (code_of(a["CourseName"]), "present" if a["Status"] else "absent"), db.iso(a["DateRecorded"])) for a in attendance[:3]] or [("No attendance yet", "")]
        grid((card("Attendance by course, %", bars(att_bars)), card("Sessions", donut([("Present", present, NAVY), ("Absent", total - present, PEACH)], "sessions"))),
             (card("Published grades (Secret)", bars(grade_bars)), card("Recent attendance", feed(*recent)), card("Quick actions", go("Request role upgrade", "upgrade", True), go("My profile", "profile"))))
    elif key in ("guest",):
        add(hero("Discover our courses", "The public catalog. Sign in for academic records.", "Public information"))
        courses = db.query("sec.usp_GetPublicCourses")
        line(*[card("", label(code_of(c["CourseName"]), "big"), label(title_of(c["CourseName"]), "h2"), label(c["PublicInfo"], "muted"),
                    act("View details", "%s - %s" % (c["CourseName"], c["PublicInfo"]))) for c in courses])
        v.addStretch()
    elif key == "users":
        users = db.query("sec.usp_ListUsers")
        title("User management", "Roles and stored clearance levels. Passwords are never shown.")
        privileged = sum(1 for u in users if u["Role"] == "Admin")
        staff_n = sum(1 for u in users if u["Role"] in ("Instructor", "TA"))
        line(stat("Privileged accounts", str(privileged), "Admin"),
             stat("Teaching staff", str(staff_n), "Instructor and TA"),
             stat("Learners and guests", str(len(users) - privileged - staff_n), "Student and Guest"))
        t = table(["Username", "Role", "Clearance"], [[u["Username"], u["Role"], db.clearance_label(u["ClearanceLevel"])] for u in users])
        for i, u in enumerate(users): t.item(i, 0).setData(Qt.UserRole, u["Username"])
        if users: t.selectRow(0)
        search = QLineEdit(placeholderText="Search"); search.setFixedWidth(240)
        role_filter = combo("All roles", "Admin", "Instructor", "TA", "Student", "Guest")
        def apply_filters():
            q = search.text().lower(); rf = role_filter.currentText()
            for r in range(t.rowCount()):
                u = t.item(r, 0).text().lower(); role = t.item(r, 1).text()
                t.setRowHidden(r, not ((q in u or q in role.lower()) and (rf == "All roles" or role == rf)))
        search.textChanged.connect(apply_filters)
        role_filter.currentTextChanged.connect(lambda _: apply_filters())
        add(card("", row(label("%d accounts" % len(users), "h2"), None, search, role_filter, button("Add user", lambda: add_user(win), True)), t))
        new_role = combo("TA", "Student", "Instructor", "Guest")
        def change_role():
            r = t.currentRow()
            if r < 0 or t.isRowHidden(r): return toast(t, "Select a user first.")
            target = t.item(r, 0).data(Qt.UserRole)
            try:
                db.execute("sec.usp_UpdateUserRole", target, new_role.currentText())
            except db.DbError as e:
                return toast(t, str(e))
            toast(t, "%s is now %s." % (target, new_role.currentText()))
            win.go("users")
        def delete_user():
            toast(t, "Account deletion is not part of the security matrix - ask the DBA to deactivate one.")
        line(None, new_role, button("Change role", change_role), button("Delete user", delete_user))
    elif key == "grades":
        courses = db.query("sec.usp_GetAssignedCourses")
        wanted = getattr(win, "_grades_course", None)
        course = next((c for c in courses if c["CourseID"] == wanted), None) or (courses[0] if courses else None)
        if course is None:
            title("Gradebook", "No course is assigned to this account.")
            v.addStretch()
        else:
            cid = course["CourseID"]
            rows_data = db.query("sec.usp_GetCourseGrades", cid)
            title("Gradebook", course["CourseName"])
            picker = combo(*[c["CourseName"] for c in courses]); picker.setCurrentText(course["CourseName"])
            def pick():
                win._grades_course = next(c["CourseID"] for c in courses if c["CourseName"] == picker.currentText())
                win.go("grades")
            picker.currentTextChanged.connect(lambda _: pick())
            search = QLineEdit(placeholderText="Search"); search.setFixedWidth(240)
            t = table(["Student ID", "Full name", "Grade", "Classification"],
                      [[str(r["StudentID"]), r["StudentName"], "" if r["Value"] is None else str(r["Value"]), "Secret"] for r in rows_data], secret=True)
            original = {}
            for i, r in enumerate(rows_data):
                original[i] = "" if r["Value"] is None else str(r["Value"])
                cell = t.item(i, 2); cell.setFlags(cell.flags() | Qt.ItemIsEditable)
            t.setEditTriggers(QTableWidget.DoubleClicked | QTableWidget.EditKeyPressed)
            search.textChanged.connect(lambda q: [t.setRowHidden(r, not any(q.lower() in t.item(r, c).text().lower() for c in range(t.columnCount()))) for r in range(t.rowCount())])
            add(card("", row(label("%d students" % len(rows_data), "h2"), None, search, picker), t))
            values = [float(r["Value"]) for r in rows_data if r["Value"] is not None]
            buckets = [("0–59", sum(1 for x in values if x < 60)), ("60–69", sum(1 for x in values if 60 <= x < 70)),
                       ("70–79", sum(1 for x in values if 70 <= x < 80)), ("80–89", sum(1 for x in values if 80 <= x < 90)),
                       ("90–100", sum(1 for x in values if 90 <= x <= 100))]
            scores = [(r["StudentName"].split()[0], float(r["Value"])) for r in rows_data if r["Value"] is not None]
            v.addLayout(row(card("Grade distribution", bars(buckets, max([n for _, n in buckets] + [1]))), card("Scores by student", bars(scores))))
            def save_grades():
                changed = []
                for r in range(t.rowCount()):
                    new = t.item(r, 2).text().strip()
                    if new == original.get(r, "") or new == "": continue
                    try: value = float(new.replace(",", "."))
                    except ValueError: return toast(t, "Grade must be a number between 0 and 100.")
                    if not 0 <= value <= 100: return toast(t, "Grade must be a number between 0 and 100.")
                    changed.append((int(t.item(r, 0).text()), value))
                if not changed: return toast(t, "Nothing changed.")
                try:
                    for sid, value in changed: db.execute("sec.usp_AddGrade", sid, cid, value)
                except db.DbError as e:
                    return toast(t, str(e))
                toast(t, "%d grade(s) saved - unpublished until released." % len(changed))
                win.go("grades")
            line(*secret(win), None, button("Save changes", save_grades, True))
    elif key == "attendance":
        courses = db.query("sec.usp_GetAssignedCourses")
        wanted = getattr(win, "_attendance_course", None)
        course = next((c for c in courses if c["CourseID"] == wanted), None) or (courses[0] if courses else None)
        if course is None:
            title("Attendance", "No course is assigned to this account. Ask an administrator to review your course assignments.")
            v.addStretch()
        else:
            cid = course["CourseID"]
            today = datetime.date.today()
            selected_day = getattr(win, "_attendance_date", None) or today
            if isinstance(selected_day, datetime.datetime):
                selected_day = selected_day.date()
            if selected_day > today:
                selected_day = today
            roster = db.query("sec.usp_GetAttendanceRoster", cid, selected_day)
            title("Attendance", "Record and review the roster for a specific course date.")
            picker = combo(*[c["CourseName"] for c in courses])
            for idx, c in enumerate(courses):
                picker.setItemData(idx, c["CourseID"])
            picker.setCurrentIndex(courses.index(course))
            picker.setMinimumWidth(280)
            date_picker = QDateEdit(QDate(selected_day.year, selected_day.month, selected_day.day))
            date_picker.setCalendarPopup(True)
            date_picker.setDisplayFormat("ddd, d MMM yyyy")
            date_picker.setMaximumDate(QDate(today.year, today.month, today.day))
            date_picker.setMinimumWidth(190)
            def pick():
                chosen_id = picker.currentData()
                if chosen_id is not None and chosen_id != cid:
                    win._attendance_course = chosen_id
                    win.go("attendance")
            picker.currentIndexChanged.connect(lambda _: pick())
            def pick_day(qdate):
                new_day = datetime.date(qdate.year(), qdate.month(), qdate.day())
                if new_day > today:
                    new_day = today
                if new_day != selected_day:
                    win._attendance_date = new_day
                    win.go("attendance")
            date_picker.dateChanged.connect(pick_day)
            controls = QFrame(); controls.setObjectName("card")
            controls_layout = QHBoxLayout(controls); controls_layout.setContentsMargins(18, 14, 18, 14); controls_layout.setSpacing(12)
            controls_layout.addWidget(label("Course", "h2")); controls_layout.addWidget(picker, 1)
            controls_layout.addSpacing(10); controls_layout.addWidget(label("Attendance date", "h2")); controls_layout.addWidget(date_picker)
            add(controls)
            present = sum(1 for r in roster if r["Present"])
            absent = sum(1 for r in roster if r["Present"] is not None and not r["Present"])
            unrecorded = sum(1 for r in roster if r["Present"] is None)
            metrics = {}
            def attendance_metric(name, value, note, color):
                frame = QFrame(); frame.setObjectName("card")
                box = QVBoxLayout(frame); box.setContentsMargins(18, 12, 18, 12); box.setSpacing(3)
                box.addWidget(label(name, "muted"))
                amount = label(str(value), "big"); amount.setStyleSheet("color:%s" % color)
                box.addWidget(amount); box.addWidget(label(note, "muted"))
                metrics[name] = amount
                return frame
            line(attendance_metric("Present", present, "students marked present", NAVY),
                 attendance_metric("Absent", absent, "students marked absent", ROSE),
                 attendance_metric("Not recorded", unrecorded, "students still unmarked", MUTED))
            t = table(["Student ID", "Full name", "Attendance status", "Classification"],
                      [[str(r["StudentID"]), r["StudentName"],
                        "—" if r["Present"] is None else ("Present" if r["Present"] else "Absent"), "Secret"] for r in roster], secret=True)
            for row_i in range(t.rowCount()):
                for col_i in range(t.columnCount()):
                    cell = t.item(row_i, col_i)
                    if cell is None: continue
                    if col_i == 2:
                        cell.setFlags(cell.flags() | Qt.ItemIsEditable)
                    else:
                        cell.setFlags(cell.flags() & ~Qt.ItemIsEditable)
            t.setItemDelegateForColumn(2, Choice(["—", "Present", "Absent"], t))
            t.setEditTriggers(QTableWidget.DoubleClicked | QTableWidget.EditKeyPressed | QTableWidget.SelectedClicked)
            def update_metrics(_item=None):
                states = [t.item(index, 2).text() for index in range(t.rowCount()) if t.item(index, 2) is not None]
                metrics["Present"].setText(str(states.count("Present")))
                metrics["Absent"].setText(str(states.count("Absent")))
                metrics["Not recorded"].setText(str(states.count("—")))
            t.itemChanged.connect(update_metrics)
            add(card("", row(label("Student roster", "h2"), None,
                              label("%d students" % len(roster), "muted")), t))
            def save_attendance():
                payload = []
                for r in range(t.rowCount()):
                    state = t.item(r, 2).text()
                    if state in ("Present", "Absent"):
                        payload.append({"id": int(t.item(r, 0).text()), "p": state == "Present"})
                if not payload: return toast(t, "Mark at least one student as present or absent before saving.")
                try:
                    db.execute("sec.usp_SaveAttendanceRoster", cid, selected_day, json.dumps(payload))
                except db.DbError as e:
                    return toast(t, str(e))
                toast(t, "Attendance saved for %d student(s) on %s." % (len(payload), selected_day.strftime("%d %b %Y")))
                win.go("attendance")
            line(*secret(win), None, button("Save attendance for this date", save_attendance, True))
    elif key == "requests":
        reqs = db.query("sec.usp_ListPendingRoleRequests")
        title("Pending role requests", "Nothing changes until you approve.")
        s2t = sum(1 for r in reqs if r["CurrentRole"] == "Student" and r["RequestedRole"] == "TA")
        t2i = sum(1 for r in reqs if r["CurrentRole"] == "TA" and r["RequestedRole"] == "Instructor")
        line(stat("Waiting", str(len(reqs)), ("oldest " + db.iso(reqs[0]["DateSubmitted"])) if reqs else "queue is clear"),
             stat("Student to TA", str(s2t), "requests"),
             stat("TA to Instructor", str(t2i), "request"))
        t = table(["Username", "Current", "Requested", "Reason", "Status"],
                  [[r["Username"], r["CurrentRole"], r["RequestedRole"], r["Reason"] or "", r["Status"]] for r in reqs])
        for i, r in enumerate(reqs): t.item(i, 0).setData(Qt.UserRole, r["RequestID"])
        if reqs: t.selectRow(0)
        search = QLineEdit(placeholderText="Search"); search.setFixedWidth(240)
        search.textChanged.connect(lambda q: [t.setRowHidden(r, not any(q.lower() in t.item(r, c).text().lower() for c in range(t.columnCount()))) for r in range(t.rowCount())])
        add(card("", row(label("%d waiting" % len(reqs), "h2"), None, search), t))
        def review(decision):
            r = t.currentRow()
            if r < 0: return toast(t, "Select a request first.")
            try:
                db.execute("sec.usp_ReviewRoleRequest", t.item(r, 0).data(Qt.UserRole), decision)
            except db.DbError as e:
                return toast(t, str(e))
            toast(t, "Request %s." % decision.lower())
            win.go("requests")
        line(None, button("Deny", lambda: review("Denied")), button("Approve", lambda: review("Approved"), True))
    elif key == "upgrade":
        mine = db.query("sec.usp_GetMyRoleRequests")
        title("Request a role upgrade", "An administrator reviews every request.")
        want = combo("TA", "Instructor")
        reason = QLineEdit(placeholderText="Why are you a good fit?")
        comments = QLineEdit()
        def submit():
            try:
                db.execute("sec.usp_SubmitRoleRequest", want.currentText(), reason.text(), comments.text() or None)
            except db.DbError as e:
                return toast(want, str(e))
            toast(want, "Request submitted - an administrator will review it.")
            reason.clear(); comments.clear()
            win.go("upgrade")
        f = card("Your request", label("Requested role"), want, label("Reason"), reason, label("Comments (optional)"), comments, button("Submit request", submit, True))
        steps = card("What happens next", *[label(f"<b style='color:{LIME}'>{i}</b>&nbsp;&nbsp;{s}") for i, s in enumerate(("You send the request. It is marked Pending.", "An administrator approves or denies it.", "Your role changes only if it is approved."), 1)])
        line(f, steps)
        add(listing("Your previous requests" if mine else "No requests yet",
                    ["Requested", "Reason", "Submitted", "Status"],
                    [[r["RequestedRole"], r["Reason"] or "", db.iso(r["DateSubmitted"]), r["Status"]] for r in mine]), 1)
    elif key == "profile":
        profile = (db.query("sec.usp_GetStudentProfile") or [{}])[0]
        full = profile.get("FullName") or db.current_user()
        initials = "".join(part[0] for part in full.split()[:2]).upper()
        student_no = profile.get("StudentNumber") or ""
        department = profile.get("Department") or ""
        dob = profile.get("DOB")
        title("My profile", "Decrypted for you by the database.")
        def who(p, w, h):
            p.setPen(Qt.NoPen); p.setBrush(QColor(LAV)); p.drawEllipse(w // 2 - 55, 20, 110, 110); text(p, (w / 2 - 55, 20, 110, 110), initials, 36, BG, True, Qt.AlignCenter)
            text(p, (0, 145, w, 34), full, 24, bold=True, align=Qt.AlignCenter); text(p, (0, 182, w, 20), "Student ID %s, %s" % (student_no, department), 13, MUTED, align=Qt.AlignCenter); ph = h - 215; p.translate((w - ph * 600 / 440) / 2, 210); campus(p, int(ph * 600 / 440), ph)
        info = [("Email", profile.get("Email") or "-"), ("Phone", profile.get("Phone") or "-"),
                ("Date of birth", dob.strftime("%d %B %Y") if dob else "-"),
                ("Department", department or "-"),
                ("Clearance", db.clearance_label(profile.get("ClearanceLevel") or 0))]
        line(card("", Art(who, 340)), card("Personal record", *[label(f"<span style='color:{MUTED}'>{a}</span><br><span style='font-size:17px'>{b}</span>") for a, b in info])); v.addStretch()
    return pg

NAMES = {"admin": "Overview", "instructor": "Overview", "ta": "Overview", "student": "Overview", "guest": "Catalog", "users": "Users", "requests": "Role requests", "grades": "Grades", "attendance": "Attendance", "profile": "My profile", "upgrade": "Role upgrade"}
ROLES = {"Admin": ["admin", "users", "requests"], "Instructor": ["instructor", "grades", "attendance"], "TA": ["ta", "attendance"], "Student": ["student", "profile", "upgrade"], "Guest": ["guest"]}

class Win(QMainWindow):
    def __init__(self):
        super().__init__(); self.setWindowTitle("SRMS design preview"); self.resize(1360, 940); self.setMinimumSize(960, 660); self.login()
    def login(self):
        db.sign_out()                       # coming back here ends the session
        self._attendance_course = None
        self._attendance_date = None
        self._grades_course = None
        root = QWidget(); root.setObjectName("page"); h = QHBoxLayout(root); h.setContentsMargins(16, 16, 16, 16); h.setSpacing(0)
        def art(p, w, ht):
            clip = QPainterPath(); clip.addRoundedRect(0, 0, w, ht, 26, 26); p.setClipPath(clip)
            sky = QLinearGradient(0, 0, 0, ht); sky.setColorAt(0, QColor("#101F3D")); sky.setColorAt(.55, QColor(NAVY)); sky.setColorAt(1, QColor("#7D97BA")); p.fillRect(0, 0, w, ht, sky)
            p.save(); p.translate(0, 230); campus(p, w, ht - 230, True); p.restore()
            p.setPen(Qt.NoPen); p.setBrush(QColor(GOLD)); p.drawRoundedRect(42, 36, 42, 42, 12, 12); p.drawPixmap(53, 47, icon("grades").pixmap(20, 20))
            text(p, (98, 34, w - 110, 26), "SRMS", 23, "#F8F5EE", True); text(p, (98, 60, w - 110, 20), "Secure Student Records Management System", 12, "#C9D6EC")
            text(p, (42, 108, w - 70, 84), "Knowledge grows where records are protected.", 30 if w > 560 else 22, "#F8F5EE", True)
            p.setPen(Qt.NoPen); p.setBrush(QColor(GOLD)); p.drawRoundedRect(42, 204, 56, 4, 2, 2)
        h.addWidget(Art(art), 11)
        side = QWidget(); outer = QVBoxLayout(side); outer.setContentsMargins(48, 0, 32, 0)
        box = QFrame(); box.setObjectName("card"); box.setMaximumWidth(440); v = QVBoxLayout(box); v.setContentsMargins(36, 34, 36, 30); v.setSpacing(9)
        shade = QGraphicsDropShadowEffect(box, blurRadius=48, offset=QPointF(0, 14)); shade.setColor(QColor(23, 41, 77, 36)); box.setGraphicsEffect(shade)
        def field(hint, kind):
            e = QLineEdit(placeholderText=hint); e.setMinimumHeight(26); e.setAccessibleName(hint); e.addAction(icon(kind), QLineEdit.LeadingPosition); return e
        user = field("Username", "profile"); pwd = field("Password", "lock"); pwd.setEchoMode(QLineEdit.Password)
        eye = pwd.addAction(icon("eye"), QLineEdit.TrailingPosition); eye.setToolTip("Show password")
        def flip():
            hidden = pwd.echoMode() == QLineEdit.Password; pwd.setEchoMode(QLineEdit.Normal if hidden else QLineEdit.Password)
            eye.setIcon(icon("eyeoff" if hidden else "eye")); eye.setToolTip("Hide password" if hidden else "Show password")
        eye.triggered.connect(flip)
        error = label(""); error.setStyleSheet("color:#9B3022;font-weight:600"); error.setMinimumHeight(34)
        go = Lift("Sign in"); go.setObjectName("primary"); go.setMinimumHeight(30); go.setCursor(Qt.PointingHandCursor)
        spin = QTimer(root); spin.setInterval(250); tick = [0]
        def animate(): tick[0] += 1; go.setText("Signing in" + " ." * (tick[0] % 4))
        spin.timeout.connect(animate)
        def mark(e, bad): e.setStyleSheet("border:2px solid #9B3022" if bad else "")
        def finish():
            spin.stop()
            failure = "Invalid username or password."
            try:
                account = db.authenticate(user.text(), pwd.text())
            except db.DbError as e:
                account = None; failure = str(e)
            if account: return self.shell(account["role"])
            go.setEnabled(True); go.setText("Sign in"); user.setEnabled(True); pwd.setEnabled(True); error.setText(failure); pwd.clear(); pwd.setFocus()
        def submit():
            if not go.isEnabled(): return
            mark(user, not user.text().strip()); mark(pwd, not pwd.text())
            if not user.text().strip() or not pwd.text(): error.setText("Enter your username and password."); return
            error.clear(); go.setEnabled(False); user.setEnabled(False); pwd.setEnabled(False); go.setText("Signing in"); spin.start(); QTimer.singleShot(1200, go, finish)
        go.clicked.connect(submit); user.returnPressed.connect(submit); pwd.returnPressed.connect(submit)
        for x in (label("Welcome back", "h1"), label("Sign in to your university account.", "muted")): v.addWidget(x)
        v.addSpacing(16)
        for x in (label("Username"), user, label("Password"), pwd, error, go): v.addWidget(x)
        outer.addStretch(); outer.addWidget(box); outer.addStretch(); h.addWidget(side, 9); self.setCentralWidget(root); user.setFocus()
        self.parts = dict(user=user, pwd=pwd, eye=eye, go=go, error=error)
    def shell(self, role):
        self.role = role; root = QWidget(); root.setObjectName("page"); h = QHBoxLayout(root); h.setContentsMargins(0, 0, 0, 0); h.setSpacing(0)
        side = QFrame(); side.setObjectName("side"); side.setFixedWidth(220); v = QVBoxLayout(side); v.setContentsMargins(16, 20, 16, 18); v.setSpacing(6)
        v.addWidget(Art(lambda p, w, ht: (p.setBrush(QColor(GOLD)), p.setPen(Qt.NoPen), p.drawRoundedRect(0, 8, 36, 36, 10, 10), p.drawPixmap(8, 16, icon("grades").pixmap(20, 20)), text(p, (48, 10, 120, 32), "SRMS", 22, "#F8F5EE", True)), 56)); self.nav = {}
        for k in ROLES[role]:
            b = button(NAMES[k], lambda k=k: self.go(k)); b.setObjectName("nav"); b.setCheckable(True); b.setIcon(icon(k)); v.addWidget(b); self.nav[k] = b
        v.addStretch(); me = card("", label(f"<b>{db.current_user()}</b>"), label(role, "muted")); me.setMaximumHeight(72); me.setStyleSheet("#card{background:#243A66;border:0}"); v.addWidget(me); v.addWidget(button("Sign out", self.login))
        self.stack = QStackedWidget(); h.addWidget(side); h.addWidget(self.stack); self.setCentralWidget(root); self.go(ROLES[role][0])
    def go(self, key):
        self.key = key
        for k, b in self.nav.items(): b.setChecked(k == key)
        try:
            pg = build(key, self)
        except db.DbError as e:
            # The database refused (or is down): show its sentence, never crash.
            pg = QWidget(); pg.setObjectName("page"); v = QVBoxLayout(pg); v.setContentsMargins(30, 26, 30, 26); v.setSpacing(12)
            v.addWidget(label("This page could not be loaded", "h1"))
            v.addWidget(label(str(e), "muted"))
            v.addWidget(button("Try again", lambda: self.go(key), True))
            v.addStretch()
        self.stack.addWidget(pg); self.stack.setCurrentWidget(pg)

app = QApplication(sys.argv)
for f in glob.glob(os.path.join(HERE, "fonts", "*.[ot]tf")): QFontDatabase.addApplicationFont(f)
app.setStyle("Fusion"); pal = app.palette()
for role, c in (("Highlight", "#24478F"), ("Accent", "#24478F"), ("Link", NAVY), ("LinkVisited", NAVY), ("Window", BG), ("Base", PANEL), ("Text", TEXT), ("WindowText", TEXT), ("ButtonText", TEXT), ("Button", BG), ("Mid", "#D8B982"), ("Midlight", "#E4ECF6"), ("Dark", "#5C6780"), ("Shadow", TEXT), ("Light", PANEL)):
    pal.setColor(getattr(QPalette, role), QColor(c))
app.setPalette(pal); app.setStyleSheet(QSS); w = Win(); w.show()
if "--shots" not in sys.argv: sys.exit(app.exec())
OUT = os.path.join(HERE, "screenshots"); shots = {}
def settle():
    for _ in range(8): app.processEvents()
def save(name, widget):
    settle(); shots[name] = widget.grab(); shots[name].save(os.path.join(OUT, name + ".png"))
plan = [("login", None), ("admin", "Admin"), ("instructor", "Instructor"), ("ta", "TA"), ("student", "Student"), ("guest", "Guest"), ("users", "Admin"), ("grades", "Instructor"), ("attendance", "TA"), ("requests", "Admin"), ("upgrade", "Student"), ("profile", "Student")]
for i, (key, role) in enumerate(plan, 1):
    if role: db.authenticate(*DEMO[role]); w.shell(role); w.go(key)
    save(f"{i:02}_{key}", w)
def grab_dialog(name):
    def take():
        d = app.activeModalWidget(); save(name, d); d.close()
    QTimer.singleShot(300, take)
def fresh():
    w.login(); settle(); return w.parts
q = fresh(); q["user"].setText("srms_student"); q["pwd"].setText("Sample#2026"); q["eye"].trigger(); save("16_login_password_shown", w)
q = fresh(); q["go"].click(); save("17_login_validation", w)
q = fresh(); q["user"].setText("srms_student"); q["pwd"].setText("x"); q["go"].click(); save("18_login_loading", w)
w.resize(960, 660); fresh(); save("19_login_small_window", w); w.resize(1360, 940); db.authenticate(*DEMO["Admin"]); w.shell("Admin")
grab_dialog("13_dialog_add_user"); add_user(w)
grab_dialog("14_dialog_export_blocked"); notice(w)
w.shell("Admin"); w.go("requests"); settle(); toast(w, "Request approved."); save("15_notification", w)
sheet = QPixmap(1980, 1780); sheet.fill(QColor(BLUSH)); p = QPainter(sheet); p.setRenderHint(QPainter.SmoothPixmapTransform)
text(p, (30, 18, 900, 44), "SRMS: Midnight and Champagne", 32, NAVY, True)
def place(name, x, y, width): p.drawPixmap(x, y, shots[name].scaledToWidth(width, Qt.SmoothTransformation))
place("01_login", 30, 80, 955); place("02_admin", 995, 80, 955)
for i, n in enumerate(("03_instructor", "04_ta", "05_student", "06_guest", "08_grades", "07_users")): place(n, 30 + (i % 3) * 643, 755 + (i // 3) * 500, 633)
p.end(); sheet.save(os.path.join(HERE, "FINAL_DESIGN_OVERVIEW.png"))
