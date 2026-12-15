// Types de marchandise proposés au client (écran « Votre demande »).
export enum GoodsType {
  Furniture = 'FURNITURE', // meubles, déménagement
  Materials = 'MATERIALS', // matériaux de construction
  Food = 'FOOD', // sacs, vivres
  Parcels = 'PARCELS', // cartons, colis
  Appliances = 'APPLIANCES', // électroménager
  Other = 'OTHER',
}

export const ALL_GOODS_TYPES = Object.values(GoodsType);
