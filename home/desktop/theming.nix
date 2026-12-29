{ config, pkgs, ... }:

{
  # ------------------------------------------------------------
  # Stylix
  # ------------------------------------------------------------

  stylix = {
    enable = true;

    base16Scheme = "${pkgs.base16-schemes}/share/themes/catppuccin-mocha.yaml";

    polarity = "dark";

    # GTK/Qt/Kitty colors are generated dynamically by matugen (~/.cache/matugen/)
    targets.gtk.enable = false;
    targets.qt.enable = false;
    targets.kitty.enable = false;

    cursor = {
      package = pkgs.catppuccin-cursors.mochaDark;
      name = "catppuccin-mocha-dark-cursors";
      size = 24;
    };

    fonts = {
      sansSerif = {
        package = pkgs.inter;
        name = "Inter";
      };

      serif = {
        package = pkgs.inter;
        name = "Inter";
      };

      monospace = {
        package = pkgs.nerd-fonts.jetbrains-mono;
        name = "JetBrainsMono Nerd Font";
      };

      emoji = {
        package = pkgs.noto-fonts-color-emoji;
        name = "Noto Color Emoji";
      };
    };

    icons = {
      enable = false;
    };
  };

  # ------------------------------------------------------------
  # GTK
  # ------------------------------------------------------------

  gtk = {
    enable = true;

    theme = {
      package = pkgs.adw-gtk3;
      name = "adw-gtk3-dark";
    };

    iconTheme = {
      package = pkgs.papirus-icon-theme;
      name = "Papirus-Matugen";
    };

    font = {
      package = pkgs.inter;
      name = "Inter";
      size = config.stylix.fonts.sizes.applications;
    };

    gtk3 = {
      extraConfig.gtk-application-prefer-dark-theme = true;
      extraCss = ''
        @import url("file://${config.home.homeDirectory}/.cache/matugen/gtk.css");

        /* Subtle frosted-glass transparency for Thunar (works with Hyprland blur
           while keeping text, icons, thumbnails, selections, and menus opaque). */
        window.thunar,
        window.thunar.background {
          background-color: alpha(@window_bg_color, 0.84);
        }

        window.thunar menubar,
        window.thunar toolbar,
        window.thunar statusbar,
        window.thunar notebook,
        window.thunar notebook > header,
        window.thunar notebook > stack,
        window.thunar scrolledwindow,
        window.thunar .standard-view,
        window.thunar .standard-view .view:not(:selected),
        window.thunar iconview:not(:selected),
        window.thunar treeview.view:not(:selected),
        window.thunar treeview.view header button {
          background-color: transparent;
        }

        window.thunar .shortcuts-pane,
        window.thunar .sidebar {
          background-color: alpha(@sidebar_shade_color, 0.35);
        }

        window.thunar .shortcuts-pane .view:not(:selected),
        window.thunar .sidebar .view:not(:selected) {
          background-color: transparent;
        }
      '';
    };

    gtk4 = {
      extraConfig.gtk-application-prefer-dark-theme = true;
      extraCss = ''
        @import url("file://${config.home.homeDirectory}/.cache/matugen/gtk.css");
      '';
    };
  };

  # ------------------------------------------------------------
  # Qt (follow GTK3 / Matugen theme)
  # ------------------------------------------------------------

  qt = {
    enable = true;
    platformTheme.name = "gtk3";
  };

  # ------------------------------------------------------------
  # Dconf (keep dark mode & dynamic Papirus-Matugen icons declarative)
  # ------------------------------------------------------------

  dconf.settings."org/gnome/desktop/interface" = {
    color-scheme = "prefer-dark";
    gtk-theme = "adw-gtk3-dark";
    icon-theme = "Papirus-Matugen";
  };
}
