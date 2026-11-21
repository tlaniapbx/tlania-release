# Tlania release files: dnf repository configuration, the release signing key, the meta
# package that installs the whole PBX, and the branding assets.
# tlania-release deliberately does NOT provide system-release/redhat-release and does not touch
# /etc/os-release: the operating system stays unmodified AlmaLinux OS 10 (decision D1).

Name:           tlania-release
Version:        0.1.0
# alpha (proof of concept), D20: pre-release Release below 1 so 0.1.0 final sorts after it
Release:        0.1.alpha1%{?dist}
%global product_label %{version} alpha
Summary:        Tlania release file and package repository configuration
License:        GPL-3.0-or-later
URL:            https://github.com/tlaniapbx/tlania-release
BuildArch:      noarch
BuildRequires:  systemd-rpm-macros
Source0:        tlania.repo
Source1:        RPM-GPG-KEY-Tlania
Source2:        tlania.issue
Source3:        tlania.motd
Source4:        branding-README.md
Source5:        LICENSE
Source6:        NOTICE
Source7:        90-tlania.preset

Requires:       epel-release

%description
Release file of Tlania, a PBX distribution based on Issabel, built for
AlmaLinux OS 10: /etc/tlania-release, the package repositories of Tlania
(signed packages and signed metadata), the public release signing key and the
console login banner. It does not replace the AlmaLinux OS release package.

%package -n tlania
Summary:        Meta package that installs the complete PBX distribution
# One requirement per line: the Phase 6 renamer maps every issabel* name to its tlania* name.
Requires:       tlania-release = %{version}-%{release}
Requires:       tlania-branding = %{version}-%{release}
Requires:       tlania-asterisk
Requires:       issabel-framework
Requires:       issabel-framework-themes-extra
Requires:       issabel-firstboot
Requires:       issabel-config_helpers
Requires:       issabelPBX
Requires:       issabel-pbx
Requires:       issabel-system
Requires:       issabel-security
Requires:       issabel-email_admin
Requires:       issabel-reports
Requires:       issabel-agenda
Requires:       issabel-endpointconfig2
Requires:       issabel-my_extension
Requires:       issabel-extras
Requires:       issabel-storage
Requires:       issabel-geoip
Requires:       issabel-packetbl
Requires:       issabel-portknock
Requires:       issabel-prosody-auth
Requires:       issabel-control-panel

%description -n tlania
Installs the complete Tlania PBX: Asterisk 24 LTS (tlania-asterisk), the web
framework, the PBX engine and every Tlania module.

%package -n tlania-branding
Summary:        Tlania artwork
License:        GPL-3.0-or-later

%description -n tlania-branding
Logos and artwork used by the Tlania web interface, reports and e-mail
templates. It contains no AlmaLinux OS logo.

%prep

%build

%install
install -D -p -m 0644 %{SOURCE0} %{buildroot}%{_sysconfdir}/yum.repos.d/tlania.repo
install -D -p -m 0644 %{SOURCE1} %{buildroot}%{_sysconfdir}/pki/rpm-gpg/RPM-GPG-KEY-Tlania
install -D -p -m 0644 %{SOURCE2} %{buildroot}%{_sysconfdir}/issue.d/tlania.issue
install -D -p -m 0644 %{SOURCE3} %{buildroot}%{_sysconfdir}/motd.d/tlania
install -D -p -m 0644 %{SOURCE4} %{buildroot}%{_datadir}/tlania/branding/README.md
install -d -m 0755 %{buildroot}%{_sysconfdir}/dnf/vars
echo "Tlania %{product_label}" > %{buildroot}%{_sysconfdir}/tlania-release
echo "%{version}" > %{buildroot}%{_sysconfdir}/dnf/vars/tlaniarelease
install -D -p -m 0644 %{SOURCE5} %{buildroot}%{_licensedir}/%{name}/LICENSE
install -D -p -m 0644 %{SOURCE6} %{buildroot}%{_licensedir}/%{name}/NOTICE
install -D -p -m 0644 %{SOURCE7} %{buildroot}%{_presetdir}/90-tlania.preset

# tlania-asterisk's %%systemd_post applies the presets only if 90-tlania.preset is already on
# disk, and rpm does not order tlania-release before it. The first install of the meta package
# applies the asterisk preset once more at the end of the transaction (%%posttrans has no
# install/upgrade argument: %%pre leaves the marker). Upgrades never re-enable it.
%pre -n tlania
if [ "$1" -eq 1 ]; then
    mkdir -p /var/lib/rpm-state && touch /var/lib/rpm-state/tlania-first-install
fi
:

%posttrans -n tlania
if [ -e /var/lib/rpm-state/tlania-first-install ]; then
    rm -f /var/lib/rpm-state/tlania-first-install
    systemctl preset asterisk.service >/dev/null 2>&1 || :
fi
:

%files
%license %{_licensedir}/%{name}/LICENSE
%license %{_licensedir}/%{name}/NOTICE
%config %{_sysconfdir}/tlania-release
%config(noreplace) %{_sysconfdir}/yum.repos.d/tlania.repo
%{_sysconfdir}/pki/rpm-gpg/RPM-GPG-KEY-Tlania
%config(noreplace) %{_sysconfdir}/issue.d/tlania.issue
%config(noreplace) %{_sysconfdir}/motd.d/tlania
%config(noreplace) %{_sysconfdir}/dnf/vars/tlaniarelease
%{_presetdir}/90-tlania.preset

%files -n tlania

%files -n tlania-branding
%dir %{_datadir}/tlania
%dir %{_datadir}/tlania/branding
%{_datadir}/tlania/branding/README.md

%changelog
* Sat Nov 21 2026 Evert Daniel Romero Garrido <taniapbx@gmail.com> - 0.1.0-0.1.alpha1
- First public build is an alpha / proof of concept: Tlania 0.1.0 alpha
  (renumbered from the unpublished 1.0-1).

* Sat Nov 21 2026 Evert Daniel Romero Garrido <taniapbx@gmail.com> - 1.0-1
- First release: tlania-release, tlania meta package, tlania-branding skeleton
- 90-tlania.preset enables asterisk.service on fresh installs.
- The first install of the tlania meta package applies the asterisk.service
  preset at the end of the transaction: tlania-asterisk's %%systemd_post may
  run before 90-tlania.preset is installed. Upgrades leave it alone.
- CI: build.sh removes the RPMs of a previous run from ci-out/ first; the
  workflow token is read-only and the actions are pinned to commit SHAs.
