from __future__ import annotations

import base64
import hashlib
import hmac
import json
import os
import secrets
import sqlite3
import time
from contextlib import asynccontextmanager
from datetime import date, datetime, timezone
from pathlib import Path
from typing import Any

from fastapi import Depends, FastAPI, Header, HTTPException, Query, status
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, ConfigDict, Field

ROOT = Path(__file__).resolve().parent
DB_PATH = Path(os.getenv("SEGUE_DB_PATH", str(ROOT / "segue_coleta.db")))
TOKEN_SECRET = os.getenv("SEGUE_TOKEN_SECRET", "local-development-change-before-deploy").encode()
ROLES = {"usuario", "motorista", "adm"}


def db() -> sqlite3.Connection:
    connection = sqlite3.connect(DB_PATH, timeout=10)
    connection.row_factory = sqlite3.Row
    connection.execute("PRAGMA foreign_keys = ON")
    return connection


def initialize() -> None:
    DB_PATH.parent.mkdir(parents=True, exist_ok=True)
    with db() as con:
        con.execute("PRAGMA journal_mode = WAL")
        con.executescript("""
        CREATE TABLE IF NOT EXISTS users (
          id INTEGER PRIMARY KEY, name TEXT NOT NULL, email TEXT NOT NULL UNIQUE COLLATE NOCASE,
          password_hash TEXT NOT NULL, role TEXT NOT NULL CHECK(role IN ('usuario','motorista','adm')),
          phone TEXT NOT NULL DEFAULT '', address TEXT NOT NULL DEFAULT '', vehicle TEXT NOT NULL DEFAULT '', active INTEGER NOT NULL DEFAULT 1,
          created_at TEXT NOT NULL
        );
        CREATE TABLE IF NOT EXISTS routes (
          id INTEGER PRIMARY KEY, name TEXT NOT NULL, neighborhood TEXT NOT NULL DEFAULT '',
          streets TEXT NOT NULL DEFAULT '[]', weekdays TEXT NOT NULL DEFAULT '[]', schedule TEXT NOT NULL DEFAULT '',
          driver_id INTEGER REFERENCES users(id) ON DELETE SET NULL, active INTEGER NOT NULL DEFAULT 1,
          created_at TEXT NOT NULL
        );
        CREATE TABLE IF NOT EXISTS collection_runs (
          id INTEGER PRIMARY KEY, route_id INTEGER NOT NULL REFERENCES routes(id) ON DELETE CASCADE,
          driver_id INTEGER NOT NULL REFERENCES users(id), started_at TEXT NOT NULL,
          finished_at TEXT, status TEXT NOT NULL DEFAULT 'em_andamento'
        );
        CREATE TABLE IF NOT EXISTS locations (
          id INTEGER PRIMARY KEY, run_id INTEGER NOT NULL REFERENCES collection_runs(id) ON DELETE CASCADE,
          latitude REAL NOT NULL, longitude REAL NOT NULL, recorded_at TEXT NOT NULL
        );
        CREATE TABLE IF NOT EXISTS special_requests (
          id INTEGER PRIMARY KEY, user_id INTEGER NOT NULL REFERENCES users(id), description TEXT NOT NULL,
          address TEXT NOT NULL DEFAULT '', image_data TEXT NOT NULL DEFAULT '', status TEXT NOT NULL DEFAULT 'recebida',
          response TEXT NOT NULL DEFAULT '', scheduled_for TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        );
        CREATE TABLE IF NOT EXISTS notifications (
          id INTEGER PRIMARY KEY, user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
          title TEXT NOT NULL, body TEXT NOT NULL, created_at TEXT NOT NULL
        );
        CREATE INDEX IF NOT EXISTS idx_routes_driver ON routes(driver_id, active);
        CREATE INDEX IF NOT EXISTS idx_runs_status ON collection_runs(status, route_id);
        CREATE INDEX IF NOT EXISTS idx_locations_run_date ON locations(run_id, recorded_at);
        CREATE INDEX IF NOT EXISTS idx_special_user ON special_requests(user_id, created_at);
        CREATE INDEX IF NOT EXISTS idx_notifications_user ON notifications(user_id, created_at);
        """)
        columns = {row["name"] for row in con.execute("PRAGMA table_info(users)").fetchall()}
        if "vehicle" not in columns:
            con.execute("ALTER TABLE users ADD COLUMN vehicle TEXT NOT NULL DEFAULT ''")
        email = os.getenv("SEGUE_INITIAL_ADMIN_EMAIL", "").strip().lower()
        password = os.getenv("SEGUE_INITIAL_ADMIN_PASSWORD", "")
        if email and password and not con.execute("SELECT 1 FROM users WHERE role='adm' LIMIT 1").fetchone():
            con.execute(
                "INSERT OR IGNORE INTO users(name,email,password_hash,role,created_at) VALUES(?,?,?,?,?)",
                ("Administrador", email, hash_password(password), "adm", now()),
            )


def now() -> str:
    return datetime.now(timezone.utc).isoformat()


def hash_password(password: str, salt: bytes | None = None) -> str:
    salt = salt or secrets.token_bytes(16)
    key = hashlib.scrypt(password.encode(), salt=salt, n=2**14, r=8, p=1)
    return f"{salt.hex()}:{key.hex()}"


def check_password(password: str, stored: str) -> bool:
    try:
        salt_hex, key_hex = stored.split(":", 1)
        actual = hashlib.scrypt(password.encode(), salt=bytes.fromhex(salt_hex), n=2**14, r=8, p=1)
        return hmac.compare_digest(actual.hex(), key_hex)
    except (ValueError, TypeError):
        return False


def b64(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).decode().rstrip("=")


def create_token(user_id: int) -> str:
    payload = b64(json.dumps({"sub": user_id, "exp": int(time.time()) + 60 * 60 * 24 * 14}).encode())
    signature = b64(hmac.new(TOKEN_SECRET, payload.encode(), hashlib.sha256).digest())
    return f"{payload}.{signature}"


def read_token(token: str) -> int:
    try:
        payload, signature = token.split(".", 1)
        expected = b64(hmac.new(TOKEN_SECRET, payload.encode(), hashlib.sha256).digest())
        if not hmac.compare_digest(signature, expected):
            raise ValueError("bad signature")
        decoded = json.loads(base64.urlsafe_b64decode(payload + "=" * (-len(payload) % 4)))
        if decoded["exp"] < time.time():
            raise ValueError("expired")
        return int(decoded["sub"])
    except (ValueError, KeyError, TypeError, json.JSONDecodeError) as exc:
        raise HTTPException(status_code=401, detail="Sessão inválida ou expirada") from exc


def public_user(row: sqlite3.Row) -> dict[str, Any]:
    return {"id": row["id"], "nome": row["name"], "email": row["email"], "tipo": row["role"],
            "telefone": row["phone"], "endereco": row["address"], "ativo": bool(row["active"]),
            "caminhao": row["vehicle"],
            "criado_em": row["created_at"]}


@asynccontextmanager
async def lifespan(_: FastAPI):
    initialize()
    yield


app = FastAPI(title="Segue Coleta API", version="1.0.0", lifespan=lifespan)
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])


class Register(BaseModel):
    nome: str = Field(min_length=2, max_length=120)
    email: str = Field(min_length=3, max_length=180)
    senha: str = Field(min_length=8, max_length=128)
    telefone: str = Field(default="", max_length=40)
    endereco: str = Field(default="", max_length=300)


class Login(BaseModel):
    email: str
    senha: str


class ProfileUpdate(BaseModel):
    nome: str | None = Field(default=None, min_length=2, max_length=120)
    email: str | None = Field(default=None, min_length=3, max_length=180)
    senha: str | None = Field(default=None, min_length=8, max_length=128)
    telefone: str | None = Field(default=None, max_length=40)
    endereco: str | None = Field(default=None, max_length=300)


class AccessCreate(Register):
    tipo: str
    caminhao: str = ""


class AccessUpdate(ProfileUpdate):
    tipo: str | None = None
    ativo: bool | None = None
    caminhao: str | None = None


class RouteInput(BaseModel):
    nome: str = Field(min_length=2, max_length=140)
    bairro: str = ""
    ruas: list[str] = []
    dias_semana: list[int] = []
    horario: str = ""
    motorista_id: int | None = None
    ativo: bool = True


class SpecialRequestInput(BaseModel):
    descricao: str = Field(min_length=3, max_length=2000)
    endereco: str = Field(default="", max_length=300)
    imagem_base64: str = ""


class SpecialRequestUpdate(BaseModel):
    status: str | None = None
    resposta: str | None = Field(default=None, max_length=2000)
    agendada_para: str | None = None


class SpecialRequestEdit(BaseModel):
    descricao: str = Field(min_length=3, max_length=2000)
    endereco: str = Field(default="", max_length=300)
    imagem_base64: str = ""


class LocationInput(BaseModel):
    percurso_id: int
    latitude: float = Field(ge=-90, le=90)
    longitude: float = Field(ge=-180, le=180)


class NotificationInput(BaseModel):
    titulo: str = Field(min_length=2, max_length=150)
    mensagem: str = Field(min_length=2, max_length=2000)
    usuario_id: int | None = None


def current_user(authorization: str | None = Header(default=None)) -> sqlite3.Row:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(status_code=401, detail="Autenticação necessária")
    user_id = read_token(authorization[7:])
    with db() as con:
        row = con.execute("SELECT * FROM users WHERE id=? AND active=1", (user_id,)).fetchone()
    if row is None:
        raise HTTPException(status_code=401, detail="Conta desativada ou inexistente")
    return row


def require_role(*roles: str):
    def dependency(user: sqlite3.Row = Depends(current_user)) -> sqlite3.Row:
        if user["role"] not in roles:
            raise HTTPException(status_code=403, detail="Seu perfil não permite esta operação")
        return user
    return dependency


def get_route(con: sqlite3.Connection, route_id: int) -> dict[str, Any] | None:
    row = con.execute("SELECT * FROM routes WHERE id=?", (route_id,)).fetchone()
    if row is None:
        return None
    return {"id": row["id"], "nome": row["name"], "bairro": row["neighborhood"],
            "ruas": json.loads(row["streets"]), "dias_semana": json.loads(row["weekdays"]),
            "horario": row["schedule"], "motorista_id": row["driver_id"], "ativo": bool(row["active"])}


@app.get("/health")
def health():
    with db() as con:
        con.execute("SELECT 1")
    return {"status": "ok", "database": "sqlite"}


@app.post("/auth/register", status_code=201)
def register(data: Register):
    try:
        with db() as con:
            cur = con.execute("INSERT INTO users(name,email,password_hash,role,phone,address,created_at) VALUES(?,?,?,?,?,?,?)",
                (data.nome.strip(), data.email.strip().lower(), hash_password(data.senha), "usuario", data.telefone, data.endereco, now()))
            row = con.execute("SELECT * FROM users WHERE id=?", (cur.lastrowid,)).fetchone()
    except sqlite3.IntegrityError as exc:
        raise HTTPException(status_code=409, detail="E-mail já cadastrado") from exc
    return {"access_token": create_token(row["id"]), "token_type": "bearer", "usuario": public_user(row)}


@app.post("/auth/login")
def login(data: Login):
    with db() as con:
        row = con.execute("SELECT * FROM users WHERE email=? COLLATE NOCASE AND active=1", (data.email.strip(),)).fetchone()
    if row is None or not check_password(data.senha, row["password_hash"]):
        raise HTTPException(status_code=401, detail="E-mail ou senha inválidos")
    return {"access_token": create_token(row["id"]), "token_type": "bearer", "usuario": public_user(row)}


@app.get("/auth/me")
def me(user: sqlite3.Row = Depends(current_user)):
    return public_user(user)


@app.patch("/auth/me")
def update_me(data: ProfileUpdate, user: sqlite3.Row = Depends(current_user)):
    values = data.model_dump(exclude_unset=True)
    fields = {"nome": "name", "email": "email", "senha": "password_hash", "telefone": "phone", "endereco": "address"}
    updates = []
    params: list[Any] = []
    for key, value in values.items():
        updates.append(f"{fields[key]}=?")
        params.append(hash_password(value) if key == "senha" else value.strip() if isinstance(value, str) else value)
    if updates:
        params.append(user["id"])
        try:
            with db() as con:
                con.execute(f"UPDATE users SET {','.join(updates)} WHERE id=?", params)
                row = con.execute("SELECT * FROM users WHERE id=?", (user["id"],)).fetchone()
        except sqlite3.IntegrityError as exc:
            raise HTTPException(status_code=409, detail="E-mail já cadastrado") from exc
        return public_user(row)
    return public_user(user)


@app.get("/users")
def users(_: sqlite3.Row = Depends(require_role("adm"))):
    with db() as con:
        rows = con.execute("SELECT * FROM users ORDER BY created_at DESC").fetchall()
    return [public_user(row) for row in rows]


@app.post("/users", status_code=201)
def create_access(data: AccessCreate, _: sqlite3.Row = Depends(require_role("adm"))):
    if data.tipo not in ROLES:
        raise HTTPException(status_code=422, detail="Perfil inválido")
    try:
        with db() as con:
            cur = con.execute("INSERT INTO users(name,email,password_hash,role,phone,address,vehicle,created_at) VALUES(?,?,?,?,?,?,?,?)",
            (data.nome.strip(), data.email.strip().lower(), hash_password(data.senha), data.tipo, data.telefone, data.endereco, data.caminhao, now()))
            row = con.execute("SELECT * FROM users WHERE id=?", (cur.lastrowid,)).fetchone()
    except sqlite3.IntegrityError as exc:
        raise HTTPException(status_code=409, detail="E-mail já cadastrado") from exc
    return public_user(row)


@app.patch("/users/{user_id}")
def update_access(user_id: int, data: AccessUpdate, admin: sqlite3.Row = Depends(require_role("adm"))):
    with db() as con:
        row = con.execute("SELECT * FROM users WHERE id=?", (user_id,)).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Conta não encontrada")
        values = data.model_dump(exclude_unset=True)
        tipo = values.pop("tipo", None)
        ativo = values.pop("ativo", None)
        fields = {"nome": "name", "email": "email", "senha": "password_hash", "telefone": "phone", "endereco": "address", "caminhao": "vehicle"}
        sets, params = [], []
        for key, value in values.items():
            sets.append(f"{fields[key]}=?")
            params.append(hash_password(value) if key == "senha" else value)
        if tipo is not None:
            if tipo not in ROLES:
                raise HTTPException(status_code=422, detail="Perfil inválido")
            sets.append("role=?"); params.append(tipo)
        if ativo is not None:
            if user_id == admin["id"] and not ativo:
                raise HTTPException(status_code=400, detail="Não é possível desativar a própria conta")
            sets.append("active=?"); params.append(int(ativo))
        if sets:
            params.append(user_id)
            try:
                con.execute(f"UPDATE users SET {','.join(sets)} WHERE id=?", params)
            except sqlite3.IntegrityError as exc:
                raise HTTPException(status_code=409, detail="E-mail já cadastrado") from exc
        result = con.execute("SELECT * FROM users WHERE id=?", (user_id,)).fetchone()
    return public_user(result)


@app.delete("/users/{user_id}", status_code=204)
def delete_access(user_id: int, admin: sqlite3.Row = Depends(require_role("adm"))):
    if user_id == admin["id"]:
        raise HTTPException(status_code=400, detail="Não é possível excluir a própria conta")
    with db() as con:
        row = con.execute("SELECT role FROM users WHERE id=?", (user_id,)).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Conta não encontrada")
        if row["role"] == "adm" and con.execute("SELECT COUNT(*) FROM users WHERE role='adm' AND active=1").fetchone()[0] <= 1:
            raise HTTPException(status_code=400, detail="Mantenha pelo menos um administrador ativo")
        con.execute("DELETE FROM users WHERE id=?", (user_id,))


@app.get("/drivers")
def drivers(_: sqlite3.Row = Depends(require_role("adm"))):
    with db() as con:
        rows = con.execute("SELECT * FROM users WHERE role='motorista' ORDER BY name").fetchall()
    return [public_user(row) for row in rows]


@app.get("/routes")
def routes(user: sqlite3.Row = Depends(current_user)):
    with db() as con:
        if user["role"] == "motorista":
            rows = con.execute("SELECT id FROM routes WHERE active=1 AND driver_id=? ORDER BY name", (user["id"],)).fetchall()
        else:
            rows = con.execute("SELECT id FROM routes WHERE active=1 ORDER BY name").fetchall()
        return [get_route(con, row["id"]) for row in rows]


@app.post("/routes", status_code=201)
def create_route(data: RouteInput, _: sqlite3.Row = Depends(require_role("adm"))):
    with db() as con:
        if data.motorista_id is not None and not con.execute("SELECT 1 FROM users WHERE id=? AND role='motorista' AND active=1", (data.motorista_id,)).fetchone():
            raise HTTPException(status_code=422, detail="Motorista inválido")
        cur = con.execute("INSERT INTO routes(name,neighborhood,streets,weekdays,schedule,driver_id,active,created_at) VALUES(?,?,?,?,?,?,?,?)",
            (data.nome, data.bairro, json.dumps(data.ruas), json.dumps(data.dias_semana), data.horario, data.motorista_id, int(data.ativo), now()))
        return get_route(con, cur.lastrowid)


@app.put("/routes/{route_id}")
def edit_route(route_id: int, data: RouteInput, _: sqlite3.Row = Depends(require_role("adm"))):
    with db() as con:
        exists = con.execute("SELECT 1 FROM routes WHERE id=?", (route_id,)).fetchone()
        if not exists: raise HTTPException(status_code=404, detail="Rota não encontrada")
        if data.motorista_id is not None and not con.execute("SELECT 1 FROM users WHERE id=? AND role='motorista' AND active=1", (data.motorista_id,)).fetchone():
            raise HTTPException(status_code=422, detail="Motorista inválido")
        con.execute("UPDATE routes SET name=?,neighborhood=?,streets=?,weekdays=?,schedule=?,driver_id=?,active=? WHERE id=?",
            (data.nome, data.bairro, json.dumps(data.ruas), json.dumps(data.dias_semana), data.horario, data.motorista_id, int(data.ativo), route_id))
        return get_route(con, route_id)


@app.delete("/routes/{route_id}", status_code=204)
def delete_route(route_id: int, _: sqlite3.Row = Depends(require_role("adm"))):
    with db() as con:
        cur = con.execute("DELETE FROM routes WHERE id=?", (route_id,))
        if not cur.rowcount: raise HTTPException(status_code=404, detail="Rota não encontrada")


@app.get("/calendar")
def calendar(dia: date | None = None, _: sqlite3.Row = Depends(current_user)):
    weekday = (dia or date.today()).isoweekday()
    with db() as con:
        rows = con.execute("SELECT id FROM routes WHERE active=1 ORDER BY schedule").fetchall()
        result = [get_route(con, row["id"]) for row in rows]
    return [route for route in result if weekday in route["dias_semana"]]


def owned_run(con: sqlite3.Connection, run_id: int, user: sqlite3.Row) -> sqlite3.Row:
    row = con.execute("SELECT * FROM collection_runs WHERE id=?", (run_id,)).fetchone()
    if row is None or (user["role"] == "motorista" and row["driver_id"] != user["id"]):
        raise HTTPException(status_code=404, detail="Percurso não encontrado")
    return row


@app.get("/driver/runs")
def driver_runs(user: sqlite3.Row = Depends(require_role("motorista", "adm"))):
    with db() as con:
        rows = con.execute("SELECT cr.*,r.name AS route_name FROM collection_runs cr JOIN routes r ON r.id=cr.route_id WHERE (?='adm' OR cr.driver_id=?) ORDER BY cr.started_at DESC", (user["role"], user["id"])).fetchall()
    return [dict(row) for row in rows]


def start_run_for_route(route_id: int, user: sqlite3.Row):
    with db() as con:
        route = con.execute("SELECT * FROM routes WHERE id=? AND active=1", (route_id,)).fetchone()
        if route is None or (user["role"] == "motorista" and route["driver_id"] != user["id"]):
            raise HTTPException(status_code=404, detail="Rota não encontrada para este motorista")
        if con.execute("SELECT 1 FROM collection_runs WHERE route_id=? AND status='em_andamento'", (route_id,)).fetchone():
            raise HTTPException(status_code=409, detail="Já existe um percurso em andamento nesta rota")
        cur = con.execute("INSERT INTO collection_runs(route_id,driver_id,started_at) VALUES(?,?,?)", (route_id, user["id"], now()))
        return dict(con.execute("SELECT * FROM collection_runs WHERE id=?", (cur.lastrowid,)).fetchone())


@app.post("/routes/{route_id}/start", status_code=201)
def start_run(route_id: int, user: sqlite3.Row = Depends(require_role("motorista"))):
    return start_run_for_route(route_id, user)


@app.post("/routes/{route_id}/finish")
def finish_run(route_id: int, user: sqlite3.Row = Depends(require_role("motorista"))):
    with db() as con:
        query = "SELECT * FROM collection_runs WHERE route_id=? AND status='em_andamento' ORDER BY id DESC LIMIT 1"
        run = con.execute(query, (route_id,)).fetchone()
        if run is None or (user["role"] == "motorista" and run["driver_id"] != user["id"]):
            raise HTTPException(status_code=404, detail="Percurso em andamento não encontrado")
        con.execute("UPDATE collection_runs SET finished_at=?,status='finalizado' WHERE id=?", (now(), run["id"]))
        return dict(con.execute("SELECT * FROM collection_runs WHERE id=?", (run["id"],)).fetchone())


@app.post("/locations", status_code=201)
def record_location(data: LocationInput, user: sqlite3.Row = Depends(require_role("motorista"))):
    with db() as con:
        run = owned_run(con, data.percurso_id, user)
        if run["status"] != "em_andamento": raise HTTPException(status_code=409, detail="Percurso finalizado")
        cur = con.execute("INSERT INTO locations(run_id,latitude,longitude,recorded_at) VALUES(?,?,?,?)", (run["id"], data.latitude, data.longitude, now()))
        return dict(con.execute("SELECT * FROM locations WHERE id=?", (cur.lastrowid,)).fetchone())


@app.get("/locations/latest")
def latest_location(route_id: int | None = None, _: sqlite3.Row = Depends(current_user)):
    sql = "SELECT l.*,r.id AS route_id,r.name AS route_name FROM locations l JOIN collection_runs cr ON cr.id=l.run_id JOIN routes r ON r.id=cr.route_id WHERE cr.status='em_andamento'"
    params: tuple[Any, ...] = ()
    if route_id is not None: sql += " AND r.id=?"; params = (route_id,)
    sql += " ORDER BY l.recorded_at DESC LIMIT 1"
    with db() as con:
        row = con.execute(sql, params).fetchone()
    return dict(row) if row else None


@app.get("/locations/active")
def active_locations(_: sqlite3.Row = Depends(require_role("adm"))):
    with db() as con:
        rows = con.execute("""
          SELECT l.*, cr.route_id, r.name AS route_name, u.name AS driver_name
          FROM collection_runs cr
          JOIN routes r ON r.id=cr.route_id
          JOIN users u ON u.id=cr.driver_id
          JOIN locations l ON l.id=(SELECT id FROM locations WHERE run_id=cr.id ORDER BY recorded_at DESC LIMIT 1)
          WHERE cr.status='em_andamento'
        """).fetchall()
    return [dict(row) for row in rows]


@app.get("/locations/history/{run_id}")
def location_history(run_id: int, user: sqlite3.Row = Depends(current_user)):
    with db() as con:
        owned_run(con, run_id, user)
        rows = con.execute("SELECT latitude,longitude,recorded_at FROM locations WHERE run_id=? ORDER BY recorded_at DESC LIMIT 500", (run_id,)).fetchall()
    return [dict(row) for row in reversed(rows)]


@app.get("/special-collections")
def list_special_requests(user: sqlite3.Row = Depends(current_user)):
    with db() as con:
        if user["role"] == "adm":
            rows = con.execute("SELECT s.*,u.name AS citizen_name,u.phone FROM special_requests s JOIN users u ON u.id=s.user_id ORDER BY s.created_at DESC").fetchall()
        else:
            rows = con.execute("SELECT * FROM special_requests WHERE user_id=? ORDER BY created_at DESC", (user["id"],)).fetchall()
    return [dict(row) for row in rows]


@app.post("/special-collections", status_code=201)
def create_special_request(data: SpecialRequestInput, user: sqlite3.Row = Depends(require_role("usuario"))):
    timestamp = now()
    with db() as con:
        cur = con.execute("INSERT INTO special_requests(user_id,description,address,image_data,created_at,updated_at) VALUES(?,?,?,?,?,?)",
            (user["id"], data.descricao, data.endereco, data.imagem_base64, timestamp, timestamp))
        return dict(con.execute("SELECT * FROM special_requests WHERE id=?", (cur.lastrowid,)).fetchone())


@app.put("/special-collections/{request_id}")
def edit_special_request(request_id: int, data: SpecialRequestEdit, user: sqlite3.Row = Depends(require_role("usuario"))):
    with db() as con:
        cur = con.execute("UPDATE special_requests SET description=?,address=?,image_data=?,updated_at=? WHERE id=? AND user_id=? AND status='recebida'",
            (data.descricao, data.endereco, data.imagem_base64, now(), request_id, user["id"]))
        if not cur.rowcount: raise HTTPException(status_code=404, detail="Pedido não encontrado ou já está em atendimento")
        return dict(con.execute("SELECT * FROM special_requests WHERE id=?", (request_id,)).fetchone())


@app.delete("/special-collections/{request_id}", status_code=204)
def delete_special_request(request_id: int, user: sqlite3.Row = Depends(require_role("usuario"))):
    with db() as con:
        cur = con.execute("DELETE FROM special_requests WHERE id=? AND user_id=? AND status='recebida'", (request_id, user["id"]))
        if not cur.rowcount: raise HTTPException(status_code=404, detail="Pedido não encontrado ou já está em atendimento")


@app.patch("/special-collections/{request_id}")
def update_special_request(request_id: int, data: SpecialRequestUpdate, user: sqlite3.Row = Depends(current_user)):
    if user["role"] != "adm": raise HTTPException(status_code=403, detail="Apenas administradores podem atualizar pedidos")
    values = data.model_dump(exclude_unset=True)
    fields = {"status": "status", "resposta": "response", "agendada_para": "scheduled_for"}
    sets, params = [], []
    for key, value in values.items(): sets.append(f"{fields[key]}=?"); params.append(value)
    if sets: sets.append("updated_at=?"); params.append(now())
    with db() as con:
        params.append(request_id)
        cur = con.execute(f"UPDATE special_requests SET {','.join(sets)} WHERE id=?" if sets else "SELECT id FROM special_requests WHERE id=?", params)
        row = con.execute("SELECT * FROM special_requests WHERE id=?", (request_id,)).fetchone()
    if row is None: raise HTTPException(status_code=404, detail="Solicitação não encontrada")
    return dict(row)


@app.get("/notifications")
def list_notifications(user: sqlite3.Row = Depends(current_user)):
    with db() as con:
        rows = con.execute("SELECT * FROM notifications WHERE user_id IS NULL OR user_id=? ORDER BY created_at DESC LIMIT 100", (user["id"],)).fetchall()
    return [dict(row) for row in rows]


@app.post("/notifications", status_code=201)
def publish_notification(data: NotificationInput, user: sqlite3.Row = Depends(require_role("adm"))):
    with db() as con:
        if data.usuario_id is not None and not con.execute("SELECT 1 FROM users WHERE id=?", (data.usuario_id,)).fetchone():
            raise HTTPException(status_code=404, detail="Usuário não encontrado")
        cur = con.execute("INSERT INTO notifications(user_id,title,body,created_at) VALUES(?,?,?,?)", (data.usuario_id, data.titulo, data.mensagem, now()))
        return dict(con.execute("SELECT * FROM notifications WHERE id=?", (cur.lastrowid,)).fetchone())


@app.delete("/notifications/{notification_id}", status_code=204)
def delete_notification(notification_id: int, _: sqlite3.Row = Depends(require_role("adm"))):
    with db() as con:
        cur = con.execute("DELETE FROM notifications WHERE id=?", (notification_id,))
        if not cur.rowcount: raise HTTPException(status_code=404, detail="Aviso não encontrado")
