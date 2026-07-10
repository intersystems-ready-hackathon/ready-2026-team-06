#!/bin/bash
# IRIS Doc — Installation Script
#
# This script installs the IRIS Doc documentation generator on an IRIS instance.
# Run this from inside the IRIS container or on the IRIS server.
#
# Usage:
#   chmod +x install.sh
#   ./install.sh /path/to/AppAgent IRISAPP
#
# Arguments:
#   $1 = Path to the AppAgent source directory (where the .cls and .py files live)
#   $2 = IRIS namespace to install into (default: IRISAPP)

SOURCE_DIR="${1:-.}"
NAMESPACE="${2:-IRISAPP}"

echo "=== IRIS Doc Installer ==="
echo "Source directory: $SOURCE_DIR"
echo "Target namespace: $NAMESPACE"
echo ""

# Step 1 — Install Python dependencies
echo "[1/4] Installing Python dependencies..."
pip3 install reportlab python-docx pypdf --break-system-packages -q 2>/dev/null
if [ $? -eq 0 ]; then
    echo "  Done."
else
    echo "  Warning: pip3 install failed. You may need to install reportlab, python-docx, and pypdf manually."
fi

# Step 2 — Load ObjectScript classes into IRIS
echo "[2/4] Loading ObjectScript classes into $NAMESPACE..."
iris session iris -U "$NAMESPACE" <<EOF
Set sc = \$System.OBJ.LoadDir("$SOURCE_DIR", "ck", , 1)
If \$\$\$ISERR(sc) { Write "ERROR: ", \$System.Status.GetErrorText(sc), ! } Else { Write "Classes loaded successfully.", ! }
Halt
EOF

# Step 3 — Create the web application
echo "[3/4] Creating /csp/appagent web application..."
iris session iris -U "%SYS" <<EOF
Set props("DispatchClass") = "AppAgent.REST"
Set props("NameSpace") = "$NAMESPACE"
Set props("AutheEnabled") = 64
Set props("MatchRoles") = ":%All"
Set props("Type") = 2
If ##class(Security.Applications).Exists("/csp/appagent") {
    Write "/csp/appagent already exists, updating...", !
    Do ##class(Security.Applications).Modify("/csp/appagent", .props)
} Else {
    Write "Creating /csp/appagent...", !
    Do ##class(Security.Applications).Create("/csp/appagent", .props)
}
Write "Web application configured.", !
Halt
EOF

# Step 4 — Verify
echo "[4/4] Verifying installation..."
iris session iris -U "$NAMESPACE" <<EOF
Set agent = ##class(AppAgent.Agent).%New()
If agent '= "" { Write "AppAgent.Agent: OK", ! } Else { Write "AppAgent.Agent: FAILED", ! }
Set tools = ##class(AppAgent.Tools.ProductionDocs).%New()
If tools '= "" { Write "AppAgent.Tools.ProductionDocs: OK", ! } Else { Write "AppAgent.Tools.ProductionDocs: FAILED", ! }
Halt
EOF

echo ""
echo "=== Installation Complete ==="
echo ""
echo "Next steps:"
echo "  1. Set the OPENAI_API_KEY environment variable on your IRIS server"
echo "  2. Build the React UI: cd iris-doc-ui && npm install && npm run build"
echo "  3. Copy the build/ folder to your web server or IRIS CSP directory"
echo "  4. Access the app at http://your-server:52773/csp/healthshare/irisapp/index.html"
echo "     or wherever you deployed the React build"
echo ""
