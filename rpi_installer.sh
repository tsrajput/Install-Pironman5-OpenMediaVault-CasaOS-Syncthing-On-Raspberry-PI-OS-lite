#!/bin/bash
################################################################################
# Raspberry Pi Complete Installer Script
# Installs: Pironman5, OpenMediaVault, CasaOS, and Syncthing
# 
# Usage: 
#   wget -O rpi-installer.sh https://your-url/rpi-installer.sh
#   chmod +x rpi-installer.sh
#   sudo ./rpi-installer.sh
#
# Author: Generated Installer Script
# Date: 2025
################################################################################

set -e  # Exit on error

# Color codes for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Log file
LOG_FILE="/var/log/rpi-installer.log"

################################################################################
# Helper Functions
################################################################################

log() {
    echo -e "${GREEN}[$(date +'%Y-%m-%d %H:%M:%S')]${NC} $1" | tee -a "$LOG_FILE"
}

error() {
    echo -e "${RED}[ERROR]${NC} $1" | tee -a "$LOG_FILE"
}

warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1" | tee -a "$LOG_FILE"
}

info() {
    echo -e "${BLUE}[INFO]${NC} $1" | tee -a "$LOG_FILE"
}

check_root() {
    if [ "$EUID" -ne 0 ]; then 
        error "Please run as root (use sudo)"
        exit 1
    fi
}

check_os() {
    if [ ! -f /etc/os-release ]; then
        error "Cannot detect OS. This script is for Raspberry Pi OS."
        exit 1
    fi
    
    . /etc/os-release
    if [[ ! "$ID" =~ ^(raspbian|debian)$ ]]; then
        error "This script is designed for Raspberry Pi OS (Debian-based)"
        exit 1
    fi
    
    log "Detected OS: $PRETTY_NAME"
}

################################################################################
# Installation Functions
################################################################################

update_system() {
    log "Updating system packages..."
    apt update -y
    apt upgrade -y
    apt install -y curl wget git apt-transport-https ca-certificates gnupg lsb-release
    log "System update completed"
}

install_pironman5() {
    log "=========================================="
    log "Installing Pironman5..."
    log "=========================================="
    
    # Configure EEPROM for GPIO power off
    info "Configuring EEPROM for GPIO power management..."
    if command -v rpi-eeprom-config &> /dev/null; then
        rpi-eeprom-config --edit || warning "Could not edit EEPROM config. You may need to manually set POWER_OFF_ON_HALT=1"
    else
        warning "rpi-eeprom-config not found. Skipping EEPROM configuration."
    fi
    
    # Install Pironman5
    info "Downloading and installing Pironman5..."
    cd /tmp
    git clone https://github.com/sunfounder/pironman5.git
    cd pironman5
    
    if [ -f "install.py" ]; then
        python3 install.py || error "Pironman5 installation failed"
    else
        warning "install.py not found, trying alternative method..."
        curl -sS https://raw.githubusercontent.com/sunfounder/pironman5/main/install.sh | bash
    fi
    
    # Enable and start service
    systemctl enable pironman5.service 2>/dev/null || warning "Could not enable pironman5 service"
    systemctl start pironman5.service 2>/dev/null || warning "Could not start pironman5 service"
    
    log "Pironman5 installation completed!"
    info "Access Pironman5 dashboard at: http://$(hostname -I | awk '{print $1}'):34001"
}

install_openmediavault() {
    log "=========================================="
    log "Installing OpenMediaVault..."
    log "=========================================="
    
    warning "OpenMediaVault will modify network settings and may change SSH configuration!"
    warning "Installation may take 20-30 minutes. Do not interrupt!"
    
    # Check if desktop environment is installed
    if dpkg -l | grep -q raspberrypi-ui-mods; then
        error "Desktop environment detected! OpenMediaVault requires Raspberry Pi OS Lite."
        error "Please reinstall with Raspberry Pi OS Lite and try again."
        return 1
    fi
    
    # Run pre-install script
    info "Running OMV pre-install script..."
    wget -O - https://raw.githubusercontent.com/OpenMediaVault-Plugin-Developers/installScript/master/preinstall | bash
    
    # Main installation
    info "Running main OMV installation script (this will take a while)..."
    wget -O - https://github.com/OpenMediaVault-Plugin-Developers/installScript/raw/master/install | bash
    
    log "OpenMediaVault installation completed!"
    info "Access OMV at: http://$(hostname -I | awk '{print $1}')"
    info "Default credentials - Username: admin, Password: openmediavault"
    warning "System will reboot at the end of this script to complete OMV setup."
}

install_casaos() {
    log "=========================================="
    log "Installing CasaOS..."
    log "=========================================="
    
    # Install dependencies
    info "Installing dependencies..."
    apt install -y curl wget
    
    # Install CasaOS
    info "Running CasaOS installation script..."
    curl -fsSL https://get.casaos.io | bash
    
    log "CasaOS installation completed!"
    info "Access CasaOS at: http://$(hostname -I | awk '{print $1}'):80"
    info "If port 80 is in use, CasaOS may use an alternative port. Check the installation output above."
}

install_syncthing() {
    log "=========================================="
    log "Installing Syncthing..."
    log "=========================================="
    
    # Add Syncthing GPG key and repository
    info "Adding Syncthing repository..."
    
    # Create keyrings directory if it doesn't exist
    mkdir -p /usr/share/keyrings
    
    # Download and add GPG key
    curl -s -o /usr/share/keyrings/syncthing-archive-keyring.gpg https://syncthing.net/release-key.gpg
    
    # Add repository
    echo "deb [signed-by=/usr/share/keyrings/syncthing-archive-keyring.gpg] https://apt.syncthing.net/ syncthing stable" | \
        tee /etc/apt/sources.list.d/syncthing.list
    
    # Update and install
    apt update -y
    apt install -y syncthing
    
    # Configure for current user
    INSTALL_USER="${SUDO_USER:-$USER}"
    if [ "$INSTALL_USER" = "root" ]; then
        warning "Running as root. Syncthing will be configured for 'pi' user by default."
        INSTALL_USER="pi"
    fi
    
    info "Configuring Syncthing for user: $INSTALL_USER"
    
    # Enable and start service
    systemctl enable syncthing@${INSTALL_USER}.service
    systemctl start syncthing@${INSTALL_USER}.service
    
    # Wait for config file to be created
    sleep 5
    
    # Modify config to allow external access
    CONFIG_FILE="/home/${INSTALL_USER}/.config/syncthing/config.xml"
    if [ -f "$CONFIG_FILE" ]; then
        info "Configuring Syncthing for remote access..."
        sed -i 's/<address>127.0.0.1:8384<\/address>/<address>0.0.0.0:8384<\/address>/g' "$CONFIG_FILE"
        systemctl restart syncthing@${INSTALL_USER}.service
    else
        warning "Syncthing config file not found. You may need to manually configure remote access."
    fi
    
    log "Syncthing installation completed!"
    info "Access Syncthing at: http://$(hostname -I | awk '{print $1}'):8384"
    info "Running as user: $INSTALL_USER"
}

################################################################################
# Interactive Menu
################################################################################

show_menu() {
    clear
    echo -e "${GREEN}=========================================="
    echo -e "Raspberry Pi Complete Installer"
    echo -e "==========================================${NC}"
    echo ""
    echo "Select what you want to install:"
    echo ""
    echo "1) Pironman5 (Case control software)"
    echo "2) OpenMediaVault (NAS solution)"
    echo "3) CasaOS (Home cloud system)"
    echo "4) Syncthing (File synchronization)"
    echo "5) Install ALL (Full setup)"
    echo "6) System Update Only"
    echo "0) Exit"
    echo ""
}

install_all() {
    log "=========================================="
    log "Installing ALL components..."
    log "=========================================="
    
    update_system
    
    # Install in order
    install_pironman5
    install_syncthing
    install_casaos
    
    # OMV last as it requires reboot
    read -p "Do you want to install OpenMediaVault? (y/n): " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        install_openmediavault
    fi
    
    log "All installations completed!"
}

show_summary() {
    log "=========================================="
    log "Installation Summary"
    log "=========================================="
    
    IP_ADDR=$(hostname -I | awk '{print $1}')
    
    echo ""
    info "Your Raspberry Pi IP Address: $IP_ADDR"
    echo ""
    
    if systemctl is-active --quiet pironman5.service; then
        info "✓ Pironman5: http://${IP_ADDR}:34001"
    fi
    
    if systemctl is-active --quiet nginx 2>/dev/null; then
        info "✓ OpenMediaVault: http://${IP_ADDR} (admin/openmediavault)"
    fi
    
    if systemctl is-active --quiet casaos.service 2>/dev/null; then
        info "✓ CasaOS: http://${IP_ADDR}:80"
    fi
    
    if systemctl is-active --quiet syncthing@*.service 2>/dev/null; then
        info "✓ Syncthing: http://${IP_ADDR}:8384"
    fi
    
    echo ""
    log "Installation log saved to: $LOG_FILE"
}

################################################################################
# Main Script
################################################################################

main() {
    check_root
    check_os
    
    # Create log file
    touch "$LOG_FILE"
    
    log "=========================================="
    log "Raspberry Pi Complete Installer Started"
    log "=========================================="
    
    if [ "$1" == "--all" ]; then
        install_all
        show_summary
        
        read -p "Reboot now to complete installation? (y/n): " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            log "Rebooting system..."
            reboot
        fi
        exit 0
    fi
    
    while true; do
        show_menu
        read -p "Enter your choice [0-6]: " choice
        
        case $choice in
            1)
                update_system
                install_pironman5
                read -p "Press Enter to continue..."
                ;;
            2)
                update_system
                install_openmediavault
                read -p "System will reboot. Press Enter to continue..."
                reboot
                ;;
            3)
                update_system
                install_casaos
                read -p "Press Enter to continue..."
                ;;
            4)
                update_system
                install_syncthing
                read -p "Press Enter to continue..."
                ;;
            5)
                install_all
                show_summary
                read -p "Reboot now to complete installation? (y/n): " -n 1 -r
                echo
                if [[ $REPLY =~ ^[Yy]$ ]]; then
                    log "Rebooting system..."
                    reboot
                fi
                ;;
            6)
                update_system
                log "System update completed!"
                read -p "Press Enter to continue..."
                ;;
            0)
                log "Exiting installer..."
                show_summary
                exit 0
                ;;
            *)
                error "Invalid option. Please try again."
                sleep 2
                ;;
        esac
    done
}

# Run main function
main "$@"