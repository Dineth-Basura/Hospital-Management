"""End-to-end API smoke test against a running backend (seeded demo data)."""
import json, sys, datetime, urllib.request, urllib.error
BASE = sys.argv[1] if len(sys.argv) > 1 else "http://localhost:8080/api"
PW = "Hospital@123"
ok = 0
def call(method, path, token=None, body=None, expect=(200, 201, 204)):
    global ok
    req = urllib.request.Request(BASE + path, method=method,
                                 data=None if body is None else json.dumps(body).encode())
    req.add_header("Content-Type", "application/json")
    if token: req.add_header("Authorization", "Bearer " + token)
    try:
        with urllib.request.urlopen(req) as r:
            status, raw = r.status, r.read()
    except urllib.error.HTTPError as e:
        status, raw = e.code, e.read()
    data = json.loads(raw) if raw else None
    if status not in (expect if isinstance(expect, tuple) else (expect,)):
        print(f"FAIL {method} {path} -> {status} {raw[:300]!r}"); sys.exit(1)
    ok += 1
    print(f"ok   {method} {path} -> {status}")
    return data
def login(u):
    return call("POST", "/auth/login", body={"username": u, "password": PW})["accessToken"]

tok = {r: login(u) for r, u in [("admin","admin"),("doc","dr.perera"),("nurse","nurse.dilani"),
       ("rec","reception"),("lab","lab.tech"),("ph","pharmacist"),("acc","accountant")]}
call("POST", "/auth/login", body={"username": "admin", "password": "wrong"}, expect=401)
call("GET", "/patients", expect=401)
call("GET", "/users", tok["doc"], expect=403)          # RBAC: doctor cannot manage users
call("GET", "/billing/invoices", tok["lab"], expect=403)
for r in tok: call("GET", "/dashboard", tok[r])
me = call("GET", "/auth/me", tok["doc"])
doctor_id = me.get("doctorId") or call("GET", "/doctors?size=50", tok["admin"])["content"][0]["id"]

# Reception registers a patient and books an appointment
p = call("POST", "/patients", tok["rec"], {"firstName": "Test", "lastName": "Patient", "gender": "MALE",
         "dateOfBirth": "1990-05-01", "phone": "0771234567", "address": "Colombo", "allergies": "Penicillin"})
pid = p["id"]
d = datetime.date.today() + datetime.timedelta(days=1)
slot = None
for i in range(14):
    day = d + datetime.timedelta(days=i)
    slots = call("GET", f"/doctors/{doctor_id}/slots?date={day}", tok["rec"])
    free = [s for s in slots if s.get("available", True)]
    if free: slot = (day, free[0]["start"]); break
appt = call("POST", "/appointments", tok["rec"], {"patientId": pid, "doctorId": doctor_id,
            "date": str(slot[0]), "startTime": slot[1], "reason": "Fever"})
call("POST", "/appointments", tok["rec"], {"patientId": pid, "doctorId": doctor_id,
     "date": str(slot[0]), "startTime": slot[1]}, expect=409)   # double booking blocked
call("PATCH", f"/appointments/{appt['id']}/status", tok["rec"], {"status": "CHECKED_IN"})

# Doctor consultation with prescription and lab order
med = call("GET", "/pharmacy/medicines?size=50", tok["ph"])["content"][0]
tt = call("GET", "/lab/test-types", tok["doc"])
tt = tt["content"] if isinstance(tt, dict) else tt
rec = call("POST", "/medical-records", tok["doc"], {"patientId": pid, "appointmentId": appt["id"],
      "chiefComplaint": "Fever 3 days", "diagnosis": "Viral fever", "bloodPressure": "120/80", "pulseRate": 82,
      "temperature": 38.2, "weightKg": 70, "prescription": [{"medicineId": med["id"], "dosage": "500mg",
      "frequency": "TDS", "durationDays": 3, "quantity": 9}], "labTestTypeIds": [tt[0]["id"]], "labPriority": "ROUTINE"})
call("GET", f"/patients/{pid}/history", tok["doc"])

# Lab: collect + result
labs = call("GET", f"/lab/tests?patientId={pid}", tok["lab"])["content"]
call("PATCH", f"/lab/tests/{labs[0]['id']}/collect", tok["lab"], {"sampleId": "S-1"})
call("PATCH", f"/lab/tests/{labs[0]['id']}/result", tok["lab"], {"resultValue": "WBC 7.2", "abnormal": False})

# Pharmacy dispense
rx = call("GET", f"/prescriptions?patientId={pid}", tok["ph"])["content"][0]
rx = call("GET", f"/prescriptions/{rx['id']}", tok["ph"])
call("POST", f"/prescriptions/{rx['id']}/dispense", tok["ph"],
     {"lines": [{"itemId": i["id"], "quantity": i["quantity"]} for i in rx["items"]]})

# Admission + discharge
adm = call("POST", "/admissions", tok["nurse"], {"patientId": pid, "doctorId": doctor_id, "ward": "Ward A",
           "bedNo": "A-12", "reason": "Observation", "dailyRate": 5000})
call("PATCH", f"/admissions/{adm['id']}/discharge", tok["doc"], {"summary": "Recovered"})

# Billing
charges = call("GET", f"/billing/unbilled?patientId={pid}", tok["acc"])
inv = call("POST", "/billing/invoices", tok["acc"], {"patientId": pid,
           "charges": [{"sourceType": c["sourceType"], "sourceId": c["sourceId"]} for c in charges],
           "discount": 0, "taxPercent": 0})
call("POST", f"/billing/invoices/{inv['id']}/payments", tok["acc"],
     {"amount": inv["totalAmount"] if "totalAmount" in inv else inv["total"], "method": "CASH"})

# Staff self-service
call("POST", "/me/check-in", tok["nurse"], expect=(200, 201, 409))
call("POST", "/me/leaves", tok["nurse"], {"leaveType": "ANNUAL", "startDate": str(d + datetime.timedelta(days=20)),
     "endDate": str(d + datetime.timedelta(days=21)), "reason": "Family"}, expect=(201, 409))

# Reports + audit
for r in ["patients", "appointments", "revenue", "pharmacy", "laboratory", "staff"]:
    call("GET", f"/reports/{r}?from={datetime.date.today().replace(day=1)}&to={datetime.date.today()}", tok["admin"])
call("GET", "/reports/patients", tok["admin"], expect=400)
call("GET", "/audit-logs", tok["admin"])
print(f"\nALL {ok} CHECKS PASSED")
