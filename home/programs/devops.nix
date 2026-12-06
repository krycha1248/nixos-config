{ pkgs, ... }:

{
  home.packages = with pkgs; [
    # Terraform
    terraform
    terraform-ls

    # Ansible
    ansible
    ansible-lint

    # Docker
    lazydocker

    # Nodejs
    nodejs
    pnpm

    # Cloudflare
    wrangler

    # Cursor
    code-cursor

    # Azure
    azure-cli
  ];
}
