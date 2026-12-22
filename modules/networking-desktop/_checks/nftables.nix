# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# The desktop firewall lets libvirt guests get an address, resolve names, and reach the network,
# lets Podman publish ports and resolve container names, and follows nixos-firewall-tool.
{
  self,
  pkgs,
  ...
}: let
  image = pkgs.dockerTools.buildImage {
    name = "fixture";
    tag = "latest";
    copyToRoot = [pkgs.busybox];
  };
in
  pkgs.testers.runNixOSTest {
    name = "networking-desktop-nftables";

    node.specialArgs.secretsEnable = false;

    nodes = {
      machine = {
        imports = [self.nixosModules.networking-desktop self.nixosModules.virtualization-desktop];
        home-manager.users.user.home.stateVersion = "26.11";
        users.users.user.isNormalUser = true;
        virtualisation = {
          memorySize = 2048;
          diskSize = 4096;
          libvirtd.enable = true;
        };
        environment.systemPackages = [pkgs.busybox pkgs.dnsutils];
      };
      peer = {
        networking.firewall.allowedTCPPorts = [80];
        environment.systemPackages = [pkgs.curl];
        services.nginx = {
          enable = true;
          virtualHosts.default.locations."/".return = "200 peer";
        };
      };
    };

    testScript = ''
      start_all()
      machine.wait_for_unit("multi-user.target")
      peer.wait_for_unit("nginx.service")

      with subtest("A libvirt guest gets an address, DNS, and network access"):
          machine.wait_for_unit("libvirtd.service")
          machine.execute("virsh net-start default")
          machine.wait_until_succeeds("ip addr show virbr0 | grep -q 192.168.122.1", timeout=30)
          # A network namespace on the bridge stands in for a guest.
          machine.succeed(
              "ip netns add guest",
              "ip link add tap0 type veth peer name eth0 netns guest",
              "ip link set tap0 master virbr0 up",
              "ip -n guest link set eth0 up",
          )
          machine.succeed(
              "printf '#!/bin/sh\n[ \"$1\" = bound ] || exit 0\n"
              "ip addr add $ip/24 dev eth0\nip route add default via $router\n' > /tmp/lease",
              "chmod +x /tmp/lease",
          )
          machine.succeed(
              "ip netns exec guest busybox udhcpc -i eth0 -n -q -t 10 -s /tmp/lease", timeout=60
          )
          machine.succeed("ip netns exec guest dig +time=3 +tries=2 @192.168.122.1 machine")
          machine.succeed("ip netns exec guest busybox wget -T 10 -qO- http://192.168.1.2 | grep -q peer")

      with subtest("Podman publishes ports and resolves container names"):
          machine.succeed("podman load -i ${image}")
          machine.succeed("podman network create fixture")
          machine.succeed(
              "podman run -d --name web --network fixture -p 8080:80 fixture "
              "sh -c 'mkdir -p /www; echo container > /www/index.html; httpd -f -p 80 -h /www'"
          )
          peer.wait_until_succeeds("curl -sf --max-time 5 http://machine:8080 | grep -q container", timeout=30)
          machine.succeed(
              "podman run --rm --network fixture fixture wget -T 10 -qO- http://web | grep -q container"
          )

      with subtest("nixos-firewall-tool opens and resets ports"):
          machine.succeed("systemd-run busybox httpd -f -p 9000 -h /etc")
          machine.wait_for_open_port(9000)
          peer.fail("curl -sf --max-time 3 http://machine:9000/hostname")
          machine.succeed("nixos-firewall-tool open tcp 9000")
          peer.succeed("curl -sf --max-time 3 http://machine:9000/hostname")
          machine.succeed("nixos-firewall-tool reset")
          peer.fail("curl -sf --max-time 3 http://machine:9000/hostname")
    '';
  }
