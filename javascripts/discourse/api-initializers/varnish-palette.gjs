import { apiInitializer } from "discourse/lib/api";
import DefaultPaletteLabel from "../components/default-palette-label.gjs";
import VarnishPaletteSelector from "../components/varnish-palette-selector.gjs";

export default apiInitializer((api) => {
  api.renderInOutlet("sidebar-footer-actions", VarnishPaletteSelector);
  api.renderInOutlet("user-preferences-interface", DefaultPaletteLabel);
});
