# bullfrog: public MX host, OVH VPS-1 in Beauharnois (terraform/mx.tf). Everything it does is
# in lib/mx-edge.nix; reached as `bullfrog` on the tailnet.
{ ... }:
{
  imports = [ ../../lib/mx-edge.nix ];
}
