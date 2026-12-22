declare module "@wordpress/block-editor" {
  import type { ComponentType } from "react";

  export type StaticBlockElementProps = {
    readonly className?: string;
  };

  export type StaticPlainTextProps = {
    readonly value: string;
    readonly onChange: (next: string) => void;
    readonly className?: string;
    readonly placeholder?: string;
    readonly "aria-label"?: string;
  };

  export interface StaticUseBlockProps {
    (props: StaticBlockElementProps): StaticBlockElementProps;
    save(props: StaticBlockElementProps): StaticBlockElementProps;
  }

  export type StaticInnerBlocksProps = StaticBlockElementProps & {
    readonly children: JSX.Element;
  };

  export interface StaticUseInnerBlocksProps {
    (
      props: StaticBlockElementProps,
      options: { readonly template?: ReadonlyArray<ReadonlyArray<unknown>> },
    ): StaticInnerBlocksProps;
    save(props: StaticBlockElementProps): StaticInnerBlocksProps;
  }

  export const useInnerBlocksProps: StaticUseInnerBlocksProps;
  export const PlainText: ComponentType<StaticPlainTextProps>;
  export const useBlockProps: StaticUseBlockProps;
}

declare module "@wordpress/blocks" {
  export function registerBlockType(
    name: string,
    settings: object,
  ): object | undefined;

  // A block transform makes the new block with it (StaticBlockRuntime).
  export function createBlock<Attributes>(
    name: string,
    attributes: Attributes,
    innerBlocks: readonly object[],
  ): object;
}
