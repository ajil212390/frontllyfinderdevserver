import django.db.models.deletion
from django.db import migrations, models
from products.migration_operations import (
    AddFieldIfMissing,
    verify_redesigned_product_schema,
)


class Migration(migrations.Migration):

    dependencies = [
        ('products', '0014_supplier_catalog_chat_and_logo'),
    ]

    operations = [
        # SQL 0018 owns these tables; keep Django's model state aligned without
        # recreating or replacing their existing data.
        migrations.SeparateDatabaseAndState(
            state_operations=[
                migrations.CreateModel(
                    name='GlobalProduct',
                    fields=[
                        ('global_product_id', models.AutoField(db_column='GlobalProductId', primary_key=True, serialize=False)),
                        ('global_product_name', models.CharField(db_column='GlobalProductName', max_length=150)),
                        ('product_image', models.TextField(blank=True, db_column='ProductImage', null=True)),
                        ('created_at', models.DateTimeField(auto_now_add=True)),
                        ('updated_at', models.DateTimeField(auto_now=True)),
                        ('category', models.ForeignKey(db_column='ProductCategoryId', on_delete=django.db.models.deletion.DO_NOTHING, to='products.productcategory')),
                        ('unit', models.ForeignKey(db_column='UnitId', on_delete=django.db.models.deletion.DO_NOTHING, to='products.productunit')),
                    ],
                    options={
                        'db_table': 'global_product',
                        'managed': False,
                    },
                ),
                migrations.CreateModel(
                    name='SupplierCatalogProduct',
                    fields=[
                        ('supplier_product_id', models.AutoField(db_column='SupplierProductId', primary_key=True, serialize=False)),
                        ('supplier_product_name', models.CharField(db_column='ProductName', max_length=150)),
                        ('is_active', models.BooleanField(db_column='IsActive', default=True)),
                        ('catalog_status_confirmed', models.BooleanField(db_column='CatalogStatusConfirmed', default=False)),
                        ('created_at', models.DateTimeField(auto_now_add=True)),
                        ('updated_at', models.DateTimeField(auto_now=True)),
                        ('global_product', models.ForeignKey(db_column='GlobalProductId', on_delete=django.db.models.deletion.DO_NOTHING, related_name='supplier_catalog_products', to='products.globalproduct')),
                        ('supplier_user', models.ForeignKey(db_column='SupplierId', on_delete=django.db.models.deletion.DO_NOTHING, related_name='supplier_catalog_products', to='products.supplieruser')),
                    ],
                    options={
                        'db_table': 'supplier_catalog_product',
                        'managed': False,
                    },
                ),
                migrations.CreateModel(
                    name='CompanySupplierMapping',
                    fields=[
                        ('map_id', models.AutoField(db_column='MappingId', primary_key=True, serialize=False)),
                        ('is_active', models.BooleanField(db_column='IsActive', default=True)),
                        ('created_at', models.DateTimeField(auto_now_add=True)),
                        ('updated_at', models.DateTimeField(auto_now=True)),
                        ('customer', models.ForeignKey(db_column='CompanyId', on_delete=django.db.models.deletion.DO_NOTHING, related_name='supplier_maps', to='products.company')),
                        ('supplier_user', models.ForeignKey(db_column='SupplierId', on_delete=django.db.models.deletion.DO_NOTHING, related_name='customer_maps', to='products.supplieruser')),
                    ],
                    options={
                        'db_table': 'company_supplier_mapping',
                        'managed': False,
                    },
                ),
                migrations.CreateModel(
                    name='MappingProduct',
                    fields=[
                        ('customer_product_id', models.BigAutoField(db_column='Id', primary_key=True, serialize=False)),
                        ('is_active', models.BooleanField(db_column='IsActive', default=True)),
                        ('created_at', models.DateTimeField(auto_now_add=True)),
                        ('updated_at', models.DateTimeField(auto_now=True)),
                        ('customer_supplier_map', models.ForeignKey(db_column='MappingId', on_delete=django.db.models.deletion.DO_NOTHING, related_name='customer_products', to='products.companysuppliermapping')),
                        ('supplier_product', models.ForeignKey(db_column='SupplierProductId', on_delete=django.db.models.deletion.DO_NOTHING, related_name='customer_links', to='products.suppliercatalogproduct')),
                        ('supplier_user', models.ForeignKey(db_column='SupplierId', on_delete=django.db.models.deletion.DO_NOTHING, related_name='mapping_products', to='products.supplieruser')),
                    ],
                    options={
                        'db_table': 'mapping_product',
                        'managed': False,
                    },
                ),
            ],
            database_operations=[],
        ),
        migrations.RunPython(
            verify_redesigned_product_schema,
            migrations.RunPython.noop,
        ),
        migrations.AlterField(
            model_name='supplierorderitem',
            name='product',
            field=models.ForeignKey(
                blank=True,
                db_column='productid',
                null=True,
                on_delete=django.db.models.deletion.SET_NULL,
                to='products.products',
            ),
        ),
        migrations.AlterField(
            model_name='supplierorderitem',
            name='price_at_order',
            field=models.DecimalField(decimal_places=2, default=0, max_digits=18),
        ),
        AddFieldIfMissing(
            model_name='supplierorderitem',
            name='supplier_catalog_product',
            field=models.ForeignKey(
                blank=True,
                db_column='supplier_catalog_product_id',
                null=True,
                on_delete=django.db.models.deletion.SET_NULL,
                to='products.suppliercatalogproduct',
            ),
        ),
        AddFieldIfMissing(
            model_name='supplierorderitem',
            name='customer_product',
            field=models.ForeignKey(
                blank=True,
                db_column='customer_product_id',
                null=True,
                on_delete=django.db.models.deletion.SET_NULL,
                to='products.mappingproduct',
            ),
        ),
    ]
