from django.db import migrations, models
from products.migration_operations import ensure_supplier_logo_column


class Migration(migrations.Migration):

    dependencies = [
        ('products', '0017_company_gst_and_excel_bills'),
    ]

    operations = [
        migrations.SeparateDatabaseAndState(
            database_operations=[
                migrations.RunPython(
                    ensure_supplier_logo_column,
                    migrations.RunPython.noop,
                ),
            ],
            state_operations=[
                migrations.AddField(
                    model_name='supplieruser',
                    name='supplierlogopath',
                    field=models.ImageField(
                        blank=True,
                        db_column='supplierlogopath',
                        max_length=2000,
                        null=True,
                        upload_to='supplier_logos/',
                    ),
                ),
            ],
        ),
    ]
