# shellcheck shell=bash
# IBM i Access ODBC driver and the Python driver ibm_db
#------------------------------------------------------------------------------
# IBM does not sign its package source (the .list it ships sets [trusted=yes]).
# Instead of trusting it for good, the package is downloaded on its own and checked
# against the SHA256 of the package index.
IBM_REPO='https://public.dhe.ibm.com/software/ibmi/products/odbc/debs'
IBM_SUITE="${IBM_SUITE:-1.1.0}"
arch="$(dpkg --print-architecture)"

index="$(curl -fsSL --retry 3 "${IBM_REPO}/dists/${IBM_SUITE}/main/binary-${arch}/Packages")"
# Newest entry of ibm-iaccess: version, file name, SHA256
read -r ibm_version ibm_file ibm_sha < <(printf '%s\n' "${index}" | awk '
    /^Package: / { pkg = $2 }
    /^Version: / { ver = $2 }
    /^Filename: / { file = $2 }
    /^SHA256: / { sha = $2 }
    /^$/ { if (pkg == "ibm-iaccess") print ver, file, sha; pkg = "" }
    END { if (pkg == "ibm-iaccess") print ver, file, sha }' | sort -V | tail -n 1)

if [[ -z "${ibm_version:-}" ]]; then
    warn 'IBM i Access: package not found in the index, skipped.'
elif [[ "$(dpkg-query -W -f='${Version}' ibm-iaccess 2>/dev/null || true)" == "${ibm_version}" ]]; then
    info "IBM i Access ${ibm_version} is up to date."
else
    deb="$(mktemp --suffix=.deb)"
    download_verified "${IBM_REPO}/${ibm_file}" "${deb}" "${ibm_sha}"
    chmod 0644 "${deb}"
    apt_get install "${deb}"
    rm -f "${deb}"
fi
install_file_once odbcinst.ini /etc/odbcinst.ini

# ibm_db in a venv of its own instead of --break-system-packages (PEP 668).
# linux/profile finds the clidriver there and sets IBM_DB_HOME.
venv="${XDG_DATA_HOME}/venvs/ibm_db"
[[ -x "${venv}/bin/python" ]] || python3 -m venv "${venv}"
"${venv}/bin/pip" install --quiet --upgrade pip ibm_db ibm_db_sa
info "ibm_db in ${venv} (run with ${venv}/bin/python)"
unset IBM_REPO IBM_SUITE arch index ibm_version ibm_file ibm_sha deb venv
