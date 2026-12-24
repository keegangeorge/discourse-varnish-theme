import Component from "@glimmer/component";
import { service } from "@ember/service";
import { themePrefix } from "virtual:theme";
import { i18n } from "discourse-i18n";

export default class DiscoveryHeading extends Component {
  @service discovery;

  get showHeading() {
    return (
      this.discovery.currentTopicList &&
      !this.discovery.category &&
      !this.discovery.tag &&
      !this.discovery.custom
    );
  }

  <template>
    {{#if this.showHeading}}
      <h1 class="vn-heading">{{i18n (themePrefix "varnish.topics")}}</h1>
    {{/if}}
  </template>
}
