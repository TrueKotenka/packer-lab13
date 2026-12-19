from flask import Flask, jsonify

app = Flask(__name__)


@app.get("/")
def index():
    return """<!doctype html>
<html lang="en">
<head><meta charset="utf-8"><title>Lab 13 | Lev Shatokhin</title></head>
<body>
  <h1>Lab 13 &middot; Flask behind Nginx</h1>
  <p>Lev Shatokhin &middot; AMI</p>
  <p>Image built with Packer. Deployed with Ansible.</p>
  <a href="/health">Health check</a>
</body>
</html>
"""


@app.get("/health")
def health():
    return jsonify(status="ok")
