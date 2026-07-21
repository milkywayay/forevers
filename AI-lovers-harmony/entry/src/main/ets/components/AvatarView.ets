@Component
export struct AvatarView {
  @Prop url: string = '';
  @Prop name: string = '';
  @Prop avatarSize: number = 48;
  build() {
    if (this.url) {
      Image(this.url).width(this.avatarSize).height(this.avatarSize).borderRadius(this.avatarSize / 2).objectFit(ImageFit.Cover)
    } else {
      Column().width(this.avatarSize).height(this.avatarSize).borderRadius(this.avatarSize / 2).backgroundColor('#DDDDDD')
    }
  }
}
