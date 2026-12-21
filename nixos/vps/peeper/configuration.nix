# peeper: public MX host, Hetzner Cloud cpx11 in Falkenstein (terraform/mx.tf). Everything it does is
# in lib/mx-edge.nix; reached as `peeper` on the tailnet.
{ ... }:
{
  imports = [ ../../lib/mx-edge.nix ];
}
