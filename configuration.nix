# Edit this configuration file to define what should be installed on
# your system.  Help is available in the configuration.nix(5) man page
# and in the NixOS manual (accessible by running ‘nixos-help’).

{
  config,
  pkgs,
  lib,
  unstable,
  ...
}:

{
  services.flatpak.enable = true;
  services.flatpak.packages = [
    "com.stremio.Stremio"
  ];
  # Bootloader.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = true;

  # Saving disk spill for cache by compression RAM Cache
  zramSwap = {
    enable = true;
    priority = 100; # Higher priority - to avoid swap usage on ssd
    memoryPercent = 50; # Allocates up to 50% of your total RAM to the compressed swap device
    algorithm = "zstd"; # Excellent compression ratio and speed
  };

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  # Enable networking
  networking.networkmanager.enable = true;
  # Delegate DNS to systemd-resolved so Tailscale MagicDNS can integrate cleanly
  networking.networkmanager.dns = "systemd-resolved";

  # Enable systemd-resolved as the single DNS owner
  services.resolved = {
    enable = true;
    settings.Resolve.FallbackDNS = [ "1.1.1.1" "8.8.8.8" ];
  };

  # Set your time zone.
  time.timeZone = "Asia/Kolkata";

  # Select internationalisation properties.
  i18n.defaultLocale = "en_IN";

  i18n.extraLocaleSettings = {
    LC_ADDRESS = "en_IN";
    LC_IDENTIFICATION = "en_IN";
    LC_MEASUREMENT = "en_IN";
    LC_MONETARY = "en_IN";
    LC_NAME = "en_IN";
    LC_NUMERIC = "en_IN";
    LC_PAPER = "en_IN";
    LC_TELEPHONE = "en_IN";
    LC_TIME = "en_IN";
  };

  # Enable the X11 windowing system.
  services.xserver.enable = true;

  hardware.graphics.enable = true;

  # Enable the GNOME Desktop Environment.
  services.displayManager.gdm.enable = true;
  services.desktopManager.gnome.enable = true;

  # Remove unwanted default GNOME apps
  environment.gnome.excludePackages = with pkgs; [
    epiphany # GNOME Web
    gnome-music # Default GNOME Music player
    totem # Default GNOME Video/Media player
  ];

  # Configure keymap in X11
  services.xserver.xkb = {
    layout = "us";
    variant = "";
  };

  ##fonts
  fonts.packages = with pkgs; [
    nerd-fonts.jetbrains-mono
    (fetchzip {
      url = "https://github.com/googlefonts/literata/archive/refs/heads/main.zip";
      hash = "sha256-IZlPLvRbHb/tDOKPL6Veh83hTrbuOD59FXNrfYmVK5E="; # The SHA-256 hash of the zip file
      stripRoot = false;
    })
  ];

  fonts.fontconfig = {
    enable = true;
    defaultFonts = {
      monospace = [ "JetBrainsMono Nerd Font" ];
      serif = [ "Literata" ];
      # sansSerif = [ "Some Sans Font" ];
    };
  };

  # Enable CUPS to print documents.
  services.printing.enable = true;

  # Enable sound with pipewire.
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
    # If you want to use JACK applications, uncomment this
    #jack.enable = true;

    # use the example session manager (no others are packaged yet so this is enabled by default,
    # no need to redefine it in your config for now)
    #media-session.enable = true;
  };

  # Enable touchpad support (enabled default in most desktopManager).
  # services.xserver.libinput.enable = true;

  # Define a user account. Don't forget to set a password with ‘passwd’.
  users.users.zeb = {
    isNormalUser = true;
    description = "Zeb";
    hashedPasswordFile = config.sops.secrets.user-password.path;
    extraGroups = [
      "networkmanager"
      "wheel"
    ];
    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJXMtOpbawqNz8dXh5Q/brquRxdwEVHLvUqljiv8xBhK termux_ssh_key"
    ];

    packages = with pkgs; [
      gnome-tweaks
      keepassxc
      qbittorrent
      freecad
      unstable.blender
      unstable.kicad
      unstable.ghostty
      unstable.google-chrome
      unstable.vesktop # Discord
      unstable.zed-editor
      (pkgs.symlinkJoin {
        name = "${unstable.strawberry.name}-portal";
        paths = [ unstable.strawberry ];
        nativeBuildInputs = [ pkgs.makeWrapper ];
        postBuild = ''
          wrapProgram $out/bin/strawberry \
            --prefix XDG_DATA_DIRS : "${pkgs.gsettings-desktop-schemas}/share/gsettings-schemas/${pkgs.gsettings-desktop-schemas.name}:${pkgs.gtk3}/share/gsettings-schemas/${pkgs.gtk3.name}" \
            --set QT_QPA_PLATFORMTHEME xdgdesktopportal
        '';
      })
      pkgs.llm-agents.herdr
      pkgs.llm-agents.antigravity-cli
      pkgs.llm-agents.opencode2
      pkgs.llm-agents.dsh
    ];
  };

  # Install firefox.
  programs.firefox.enable = true;
  programs.xwayland.enable = true;
  programs.nix-ld.enable = true;
  programs.starship.enable = true;

  programs.zsh = {
    enable = true;
    autosuggestions.enable = true;
    syntaxHighlighting.enable = true;
  };

  users.users.zeb.shell = pkgs.zsh;

  programs.nix-ld.libraries = with pkgs; [
    stdenv.cc.cc
    zlib
    openssl
    libuuid
    libxcrypt-legacy
  ];

  # Allow unfree packages
  nixpkgs.config.allowUnfree = true;

  environment.sessionVariables = {
    NIXPKGS_ALLOW_UNFREE = "1";
  };

  # Used to query the same auth used by IDEs - from gnome keyring
  programs.git = {
    enable = true;
    package = pkgs.git.override { withLibsecret = true; };
    config = {
      core.editor = "micro";
    };
  };

  environment.variables = {
    EDITOR = "micro";
    VISUAL = "zed";
  };
  # List packages installed in system profile. To search, run:
  # $ nix search wget
  environment.systemPackages = with pkgs; [
    # networking
    wget
    curl

    # Core tools
    micro
    pciutils
    usbutils
    btop
    unzip
    wl-clipboard

    # nix setup
    nixfmt
    nix-direnv
    direnv
    nixd

    # Password management
    age
    sops
  ];

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  nix.settings.auto-optimise-store = false;
  nix.optimise = {
    automatic = true;
    dates = [ "weekly" ];
  };
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 7d";
  };

  ## keybindings
  programs.dconf.profiles.user.databases = [
    {
      settings = {
        # Window cycling configurations
        "org/gnome/desktop/wm/keybindings" = {
          switch-windows = [ "<Alt>Tab" ];
          switch-windows-backward = [ "<Shift><Alt>Tab" ];

          switch-applications = lib.gvariant.mkEmptyArray lib.gvariant.type.string;
          switch-applications-backward = lib.gvariant.mkEmptyArray lib.gvariant.type.string;
        };

        # Screenshot UI on Super+Shift+S (like Windows), keep Print too
        "org/gnome/shell/keybindings" = {
          show-screenshot-ui = [ "Print" "<Super><Shift>s" ];
        };

        # Define the list of custom keybindings paths
        "org/gnome/settings-daemon/plugins/media-keys" = {
          custom-keybindings = [
            "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom0/"
          ];
        };

        # Configure custom0 to run Ghostty on Super+T
        "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom0" = {
          name = "Open Ghostty";
          command = "ghostty";
          binding = "<Super>t";
        };
      };
    }
  ];

  # Some programs need SUID wrappers, can be configured further or are
  # started in user sessions.
  # programs.mtr.enable = true;
  # programs.gnupg.agent = {
  #   enable = true;
  #   enableSSHSupport = true;
  # };

  # Enable Tailscale
  services.tailscale.enable = true;

  # Syncthing for peer-to-peer sync (e.g., KeePass .kdbx over Tailscale)
  services.syncthing = {
    enable = true;
    user = "zeb";
    group = "users";
    dataDir = "/home/zeb";
    configDir = "/home/zeb/.config/syncthing";
    openDefaultPorts = false; # Restrict sync traffic to tailscale0 below; GUI stays on 127.0.0.1:8384.
    overrideDevices = false;
    overrideFolders = false;
  };

  # Enable the OpenSSH daemon.
  services.openssh = {
    enable = true;
    openFirewall = false; # Don't open port 22 globally; we scope it to tailscale0 below.
    settings = {
      PasswordAuthentication = false;
      PermitRootLogin = "no";
    };
  };

  # Allow SSH and Syncthing only on the Tailscale interface — blocks wlan0/eth0.
  networking.firewall.interfaces."tailscale0" = {
    allowedTCPPorts = [ 22 22000 ];
    allowedUDPPorts = [ 22000 21027 ];
  };

  # This value determines the NixOS release from which the default
  # settings for stateful data, like file locations and database versions
  # on your system were taken. It‘s perfectly fine and recommended to leave
  # this value at the release version of the first install of this system.
  # Before changing this value read the documentation for this option
  # (e.g. man configuration.nix or on https://nixos.org/nixos/options.html).
  system.stateVersion = "25.11"; # Did you read the comment?

  sops = {
    defaultSopsFile = ./secrets.yaml;
    defaultSopsFormat = "yaml";
    age = {
      keyFile = null;
      sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
    };
    secrets = {
      user-password = {
        neededForUsers = true;
      };
    };
  };

}
